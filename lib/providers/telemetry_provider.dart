import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:collection';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

import '../utils/rc_link_health.dart';
import '../utils/fc_param_request_policy.dart';
import '../models/esc_protocol_profile.dart';
import '../models/telemetry_data.dart';
import '../services/mavlink_network.dart';
import '../models/telemetry_core_digest.dart';
import '../utils/rcout_banner_parser.dart';
import '../utils/link_protocol_guard.dart';
import '../utils/autopilot_display.dart';
import '../protocol/mavlink_official_parser.dart';
import '../protocol/mp_style/mp_style_packet_reader.dart';
import '../protocol/mavlink_command_builder.dart';
import 'link_stream_budget.dart';
import '../protocol/mavlink_data_decoder.dart' hide TelemetryData;
import '../protocol/mavlink_adapter_listener.dart';
import '../protocol/mavlink_envelope.dart';
import '../protocol/crsf_parser.dart';
import '../services/connection_service.dart'
    show
        ConnectionService,
        ConnectionStatus,
        ProtocolType,
        ConnectionType,
        VehicleConnectionInfo;
import '../services/mission_service.dart';
import '../services/terrain_protocol_service.dart';
import '../models/mission.dart';
import '../utils/mission_sync.dart';
import '../utils/vehicle_type_detector.dart';
import '../services/alert_service.dart';
import '../models/compass_cal_report.dart';
import '../services/voice_service.dart';
import '../services/storage_service.dart';
import '../services/remote_id_outbound_service.dart';
import '../services/flight_log_service.dart';
import '../services/crash_log_service.dart';
import '../services/flight_log_transfer_guard.dart';
import '../services/mission_protocol_guard.dart';
import '../services/mavlink_ftp_service.dart';
import '../services/ardupilot_packed_params.dart';
import '../services/video/mavlink_video_autostream_service.dart';
import '../services/mavlink_inspector_service.dart';
import '../providers/vibration_provider.dart';
import '../config/app_performance_hints.dart';
import '../utils/performance_monitor.dart';
import '../utils/latency_probe.dart';
import '../utils/param_sync_stage.dart';
import '../utils/ble_timeline.dart';
import '../utils/param_pck_policy.dart';
import '../utils/usb_port_classifier.dart';
import '../services/ble_bulk_download_memory.dart';
import '../utils/settings_input_focus_scope.dart';
import '../utils/flight_control_settings_scope.dart';
import '../utils/statustext_dialog_helper.dart';
import '../services/fc_settings_param_manifest.dart';
import '../models/flight_trail_sample.dart';

import 'package:latlong2/latlong.dart';
import '../utils/app_text.dart';

/// 主界面当前绑定的载具（遥测显示 + 指令目标统一来源）。
class _ActiveDisplayVehicle {
  const _ActiveDisplayVehicle({
    this.connectionId,
    required this.systemId,
    required this.componentId,
  });

  /// null = 主 MAVLink 连接；非 null = 次要 TCP/UDP 连接 ID。
  final String? connectionId;
  final int systemId;
  final int componentId;
}

/// 次要连接遥测新鲜度元数据。
class SecondaryTelemetryMeta {
  DateTime? lastPositionUpdate;
  DateTime? lastHeartbeat;
}

/// 遥测仍集中在此 [ChangeNotifier]；HUD/PFD 等高频 UI 应通过 digest/Selector/局部
/// [Listenable]（例如主界面 MP 块）订阅子集，避免整屏 [Consumer] 与 MAVLink 热路径 1:1 重建。
class TelemetryProvider with ChangeNotifier {
  final TelemetryData _telemetryData = TelemetryData();
  final MavlinkOfficialParser _mavlinkParser = MavlinkOfficialParser();
  late final CrsfParser _crsfParser;
  final ConnectionService _connectionService = ConnectionService();
  final AlertService _alertService = AlertService();
  final VoiceService _voiceService = VoiceService();
  final StorageService _storageService = StorageService();
  final FlightLogService _flightLogService = FlightLogService();

  // MAVLink FTP服务实例（用于从飞控读取文件）
  MavlinkFtpService? _ftpService;

  // 任务服务（从飞控下载航点，供主界面和任务规划共用）
  late final MissionService _missionService;
  late final TerrainProtocolService _terrainProtocolService;
  final VibrationProvider _vibrationProvider = VibrationProvider();
  final MavlinkInspectorService _mavlinkInspectorService =
      MavlinkInspectorService();
  Mission? _missionFromFc;

  /// 任务规划界面设置的 HOME 点（供主界面地图/RTL 显示，与任务规划右上角同步）
  double? _missionPlanningHomeLat;
  double? _missionPlanningHomeLon;
  double? _missionPlanningHomeAlt;

  /// 最近一次 HOME_POSITION（WGS84），与任务规划是否注册 [onHomePositionCallback] 无关
  double? _lastHomePositionLat;
  double? _lastHomePositionLon;
  double? _lastHomePositionAlt;

  // 获取当前协议类型
  ProtocolType get currentProtocol => _connectionService.detectedProtocol;

  /// 高频 UI 可优先订阅此轻量快照，逐步减少对完整 Provider 的宽订阅。
  TelemetryCoreDigest get coreDigest =>
      TelemetryCoreDigest.fromTelemetryData(_telemetryData);

  // 检查是否使用CRSF协议
  bool get isCrsfProtocol => currentProtocol == ProtocolType.crsf;

  // 检查是否使用MSP协议（INAV/Betaflight类飞控）
  bool get isMspProtocol => currentProtocol == ProtocolType.msp;

  /// 固件是否为 INAV（含 INAV 跑 MAVLink 遥测的情况）。
  ///
  /// INAV 可以只把遥测走 MAVLink（协议识别成 mavlink2），但**参数配置必须走 MSP**。
  /// 只看 [isMspProtocol] 会把它当成 ArduPilot，跳进 AP 参数页 —— 那里一条
  /// 参数都读不到（用户反馈"进了 AP 界面但没参数"）。
  bool get isInavFirmware {
    if (currentProtocol == ProtocolType.msp) {
      // MSP 族里靠 fcVariant 区分：BTFL = Betaflight，其余按 INAV
      return _mspFcVariantForDisplay != 'BTFL';
    }
    if (currentProtocol == ProtocolType.unknown) return false;
    final blob = '${_telemetryData.firmwareName ?? ''} '
            '${_telemetryData.firmwareDisplay ?? ''}'
        .toLowerCase();
    if (blob.contains('inav')) return true;
    if (blob.contains('betaflight') || blob.contains('btfl')) return false;
    return _telemetryData.autopilotType ==
        MavlinkCommandBuilder.MAV_AUTOPILOT_INAV;
  }

  /// 设备详情/概览用 Autopilot 展示名（MSP 优先识别 INAV，避免心跳 autopilot=3 误判为 ArduPilot）。
  String get autopilotDisplayLabel => autopilotDisplayLabelFor(
    telemetry: _telemetryData,
    protocol: currentProtocol,
    mspFcVariant: _mspFcVariantForDisplay,
  );

  /// MSP 链路上的固件标识（BTFL / INAV）。
  ///
  /// MSP 协议族里 INAV 与 Betaflight 共用一套帧格式，只看协议分不开；
  /// 用 `MSP_FC_VARIANT` 读到的固件名（由 [_refreshMspFirmwareInfoForUi] 写入
  /// [TelemetryData.firmwareName]）兜底，避免 Betaflight 被显示成 INAV。
  String? get _mspFcVariantForDisplay {
    final name = (_telemetryData.firmwareName ?? '').trim().toLowerCase();
    if (name == 'betaflight' || name == 'btfl') return 'BTFL';
    if (name == 'inav') return 'INAV';
    return null;
  }

  /// 协议未识别或已为 MAVLink：允许 REQUEST_DATA_STREAM / SET_MESSAGE_INTERVAL 等上行（对齐 QGC：静默链路需地面站先发）。
  bool get _shouldRequestMavlinkStreams {
    if (!_connectionService.isConnected) return false;
    // DataFlash 日志下载期间不请求/刷新任何数据流：让出全部链路带宽给 LOG_DATA（对齐 Mission Planner），
    // 既加快下载又减少主线程解析负载。下载结束后由 30s 定时器/HEARTBEAT 自动恢复。
    if (FlightLogTransferGuard.isActive) return false;
    final p = currentProtocol;
    return p == ProtocolType.unknown ||
        p == ProtocolType.mavlink ||
        p == ProtocolType.mavlink2;
  }

  // 获取连接服务（用于FTP等功能）
  ConnectionService get connectionService => _connectionService;

  /// 共享 MAVLink FTP 实例（uarts.txt 等文件读取须使用此实例以接收响应）。
  MavlinkFtpService? get ftpService {
    _initFtpService();
    return _ftpService;
  }

  /// MAVLink 地形协议服务（TERRAIN_REQUEST/DATA/CHECK）
  TerrainProtocolService get terrainProtocolService => _terrainProtocolService;

  /// VIBRATION (241) 实时数据
  VibrationProvider get vibrationProvider => _vibrationProvider;

  /// MAVLink Inspector 旁路监听
  MavlinkInspectorService get mavlinkInspectorService =>
      _mavlinkInspectorService;

  // 静态TelemetryProvider实例引用（用于从静态方法访问实例成员）
  static TelemetryProvider? _instance;

  /// 获取当前 TelemetryProvider 实例（用于无 context 处读取 telemetryData，如协议探测时检查 autopilotType）
  static TelemetryProvider? get instance => _instance;

  /// 设置 CAN 帧回调（用于 DroneCAN 页接收 CAN_FRAME/CANFD_FRAME）。传 null 表示注销。
  void setCanFrameCallback(
    void Function(int bus, int id, bool isCanFd, List<int> data)? callback,
  ) {
    _mavlinkParser.onCanFrame = callback;
  }

  StreamSubscription? _dataSubscription;
  StreamSubscription<ProtocolType>? _protocolDetectedSub;
  bool _disposedForNotify = false;
  bool _upgradeModeListenerRegistered = false;

  // 多设备：当前选中的载具（null = Primary connection）
  String? _currentVehicleId;

  /// 主界面统一载具绑定：选哪个 SYS ID，HUD/地图/指令就用哪台飞机的数据。
  _ActiveDisplayVehicle? _activeDisplayVehicle;
  _ActiveDisplayVehicle? get activeDisplayVehicle => _activeDisplayVehicle;

  DateTime? _primaryHudLastPositionUpdate;
  DateTime? _primaryHudLastHeartbeat;
  DateTime? get primaryHudLastPositionUpdate => _primaryHudLastPositionUpdate;
  DateTime? get primaryHudLastHeartbeat => _primaryHudLastHeartbeat;

  final Map<String, SecondaryTelemetryMeta> _secondaryTelemetryMeta = {};
  Map<String, SecondaryTelemetryMeta> get secondaryTelemetryMeta =>
      Map.unmodifiable(_secondaryTelemetryMeta);
  String? get currentVehicleId => _currentVehicleId;
  set currentVehicleId(String? id) {
    if (_currentVehicleId == id) return;
    if (id != null && _secondaryParsers.containsKey(id)) {
      final t = _secondaryParsers[id]!.telemetryData;
      final sys = t.systemId;
      final comp = t.componentId > 0 ? t.componentId : 1;
      if (sys > 0) {
        unawaited(selectDisplayVehicleByKey('$id|$sys|$comp'));
        return;
      }
    }
    _currentVehicleId = id;
    _connectionService.currentVehicleId = id;
    notifyListeners();
  }

  /// 多设备：次要连接的遥测数据（供地图多机显示）
  Map<String, TelemetryData> get secondaryTelemetryData {
    return Map.fromEntries(
      _secondaryParsers.entries.map(
        (e) => MapEntry(e.key, e.value.telemetryData),
      ),
    );
  }

  final Map<String, MavlinkOfficialParser> _secondaryParsers = {};
  final Map<String, StreamSubscription<List<int>>> _secondarySubscriptions = {};
  void _refreshSecondarySubscriptions() {
    final list = _connectionService.secondaryVehicleList;
    final connectedIds = list
        .where((v) => v.status == ConnectionStatus.connected)
        .map((v) => v.id)
        .toSet();
    for (final id in connectedIds) {
      if (_secondarySubscriptions.containsKey(id)) continue;
      final stream = _connectionService.getSecondaryDataStream(id);
      if (stream == null) continue;
      final info = _secondaryInfoForId(list, id);
      final parser = MavlinkOfficialParser(connectionId: id);
      if (info?.systemId != null && info!.systemId! > 0) {
        parser.setAllowedDeviceIds(info.systemId, info.componentId ?? 1);
      }
      _secondaryTelemetryMeta.putIfAbsent(id, () => SecondaryTelemetryMeta());
      parser.adapterListener.onHeartbeatSeen = (systemId, componentId) {
        _connectionService.updateSecondaryVehicleIds(id, systemId, componentId);
        parser.setAllowedDeviceIds(systemId, componentId);
        final meta = _secondaryTelemetryMeta.putIfAbsent(
          id,
          () => SecondaryTelemetryMeta(),
        );
        meta.lastHeartbeat = DateTime.now();
      };
      parser.adapterListener.onDataUpdated = (_) {
        final source = parser.adapterListener.currentEnvelope?.sourceSystem;
        final context = source == null
            ? null
            : MavlinkNetwork.instance.vehicleFor(
                connectionId: id,
                systemId: source,
              );
        final parsed = context?.telemetry ?? parser.telemetryData;
        final meta = _secondaryTelemetryMeta.putIfAbsent(
          id,
          () => SecondaryTelemetryMeta(),
        );
        if (parsed.latitude.abs() > 1e-6 || parsed.longitude.abs() > 1e-6) {
          meta.lastPositionUpdate = DateTime.now();
        }
        if (!_shouldApplySecondaryHudUpdate(id, parsed)) return;
        _replaceHudTelemetryFromSnapshot(parsed);
        _throttledNotifyListeners(isCritical: true);
      };
      parser.onParameterReceived = (count, index) {
        final selected = _activeDisplayVehicle;
        if (selected?.connectionId != id ||
            selected?.systemId !=
                parser.adapterListener.currentEnvelope?.sourceSystem) {
          return;
        }
        _parameterCount = count > 0 ? count : _parameterCount;
        _receivedParamIndices.add(index);
        _parameterLoaded = math.max(
          _receivedParamIndices.length,
          _parameters.length,
        );
        _lastParamReceivedTime = DateTime.now();
        _throttleParamLoadNotifyListeners();
      };
      parser
          .adapterListener
          .onParameterValueReceived = (paramId, paramValue, paramType) {
        final envelope = parser.adapterListener.currentEnvelope;
        if (envelope == null || !_isEnvelopeForParamReception(envelope)) return;
        _parameters[paramId] = paramValue;
        _parameterTypes[paramId] = paramType;
        _parameterLoaded = math.max(_parameterLoaded, _parameters.length);
        _lastParamReceivedTime = DateTime.now();
        _throttleParamLoadNotifyListeners();
      };
      parser.adapterListener.onFileTransferProtocolReceived =
          (Uint8List payload) {
            _handleFtpResponseFrom(parser.adapterListener, payload);
          };
      parser.onVideoStreamInformation = (uri, streamType, encoding) {
        unawaited(
          MavlinkVideoAutostreamService.apply(
            uri,
            streamType,
            encoding: encoding,
          ),
        );
      };
      _secondaryParsers[id] = parser;
      _secondarySubscriptions[id] = stream.listen(
        (data) {
          if (data.isEmpty) return;
          if (_connectionService.isAm32ExclusiveModeNotifier.value) return;
          try {
            parser.parseData(data);
          } catch (_) {}
        },
        onError: (_) {},
        onDone: () {},
      );
    }
    for (final id in _secondarySubscriptions.keys.toList()) {
      if (!connectedIds.contains(id)) {
        _secondarySubscriptions[id]?.cancel();
        _secondarySubscriptions.remove(id);
        // 解析器自带 10s 统计定时器，丢弃前必须停掉，否则每断一个连接
        // 就多一个常驻定时器。
        _secondaryParsers.remove(id)?.dispose();
        _secondaryTelemetryMeta.remove(id);
        MavlinkNetwork.instance.clear(connectionId: id);
        if (_activeDisplayVehicle?.connectionId == id) {
          _activeDisplayVehicle = null;
        }
      }
    }
  }

  bool _shouldApplySecondaryHudUpdate(
    String connectionId,
    TelemetryData parsed,
  ) {
    final sel = _activeDisplayVehicle;
    if (sel == null) return false;
    if (sel.connectionId != connectionId) return false;
    return parsed.systemId == sel.systemId &&
        parsed.componentId == sel.componentId;
  }

  VehicleConnectionInfo? _secondaryInfoForId(
    List<VehicleConnectionInfo> list,
    String id,
  ) {
    for (final v in list) {
      if (v.id == id) return v;
    }
    return null;
  }

  void _syncSecondaryToPrimary(String vehicleId) {
    final parser = _secondaryParsers[vehicleId];
    if (parser != null) _telemetryData.copyFrom(parser.telemetryData);
  }

  void _onUpgradeModeChanged() {
    final exclusive = _connectionService.blocksMavlinkTelemetryParsing;
    if (exclusive) {
      // 升级时取消所有其他协议：暂停数据消费，并停止 MAVLink 数据流定时请求，仅固件升级使用链路
      _dataSubscription?.pause();
      _dataStreamRefreshTimer?.cancel();
      _dataStreamRefreshTimer = null;
    } else {
      _dataSubscription?.resume();
      _startDataStreamRefreshTimer();
    }
  }

  /// 启动 MAVLink 数据流定期请求定时器（每 30 秒）；升级期间不运行，由 _onUpgradeModeChanged 退出时恢复
  void _startDataStreamRefreshTimer() {
    _dataStreamRefreshTimer?.cancel();
    _dataStreamRefreshTimer = Timer.periodic(const Duration(seconds: 30), (
      timer,
    ) {
      if (_connectionService.isConnected) {
        if (!_shouldRequestMavlinkStreams) return;
        // 拉参期不再反复下发 stop：实测它会周期性覆盖 SET_MESSAGE_INTERVAL
        // 设好的 ATTITUDE 20Hz，导致连接后十几秒姿态卡在 1~2Hz。
        // 首轮 stop 只在 _requestDataStreamsForParamLoading 入口发一次；
        // 这里统一走正常流请求（消息预算的频率优先）。
        if (_isLoadingParameters && !_paramBackgroundGapFill) {
          if (_paramSyncStage == ParamSyncStage.paramList) {
            // 已回退逐条读取：本身要跑几分钟，不能再压到 1Hz 让界面"死"，
            // 也不能走整轮 _requestDataStreams（会重置 SR 参数、抢 PARAM_VALUE
            // 的带宽）。只维持一条 4Hz 姿态。
            if (_isSlowSerialLink) {
              unawaited(sendSetMessageInterval(messageId: 30, rateHz: 4));
            }
          } else {
            _requestDataStreamsForParamLoading();
          }
        } else {
          _requestDataStreams();
        }
      }
    });
  }

  Timer? _connectionCheckTimer;
  Timer? _deferredConnectionStatusTimer;
  Timer? _systemAlertCheckTimer;
  Timer? _telemetryBroadcastTimer; // 遥测状态定时播报定时器
  ConnectionStatus _lastConnectionStatus = ConnectionStatus.disconnected;
  bool _connectionStatusDirtyWhileSuppressed = false;

  static const Distance _flightTrailDistance = Distance();
  static const double _flightTrailMinStepM = 3.0;
  static const int _flightTrailMaxSamples = 3000;
  final List<FlightTrailSample> _flightTrailSamples = [];
  int _flightTrailRevision = 0;
  bool? _flightTrailWasArmed;

  /// 解锁期间记录的 WGS84 飞行轨迹（遥测侧持续采样，界面可增量同步）。
  List<FlightTrailSample> get flightTrailSamples =>
      List.unmodifiable(_flightTrailSamples);

  /// 轨迹修订号：每次增删采样点 +1。
  int get flightTrailRevision => _flightTrailRevision;

  void clearFlightTrail() {
    if (_flightTrailSamples.isEmpty && _flightTrailWasArmed == null) return;
    _flightTrailSamples.clear();
    _flightTrailWasArmed = null;
    _flightTrailRevision++;
  }

  void _recordFlightTrailSampleAt({
    required double latitude,
    required double longitude,
    required double relativeAltitudeM,
  }) {
    if (!_connectionService.isConnected) return;
    if (latitude.abs() < 1.0 && longitude.abs() < 1.0) return;

    final armed = isArmedForDisplay;
    if (_flightTrailWasArmed == false && armed) {
      _flightTrailSamples.clear();
      _flightTrailRevision++;
    }
    _flightTrailWasArmed = armed;
    if (!armed) return;

    if (_flightTrailSamples.isNotEmpty) {
      final last = _flightTrailSamples.last;
      final distM = _flightTrailDistance.as(
        LengthUnit.Meter,
        LatLng(last.latitude, last.longitude),
        LatLng(latitude, longitude),
      );
      if (distM < _flightTrailMinStepM) return;
    }

    _flightTrailSamples.add(
      FlightTrailSample(
        latitude: latitude,
        longitude: longitude,
        relativeAltitudeM: relativeAltitudeM,
      ),
    );
    if (_flightTrailSamples.length > _flightTrailMaxSamples) {
      _flightTrailSamples.removeAt(0);
    }
    _flightTrailRevision++;
  }

  void _recordFlightTrailSample() {
    _recordFlightTrailSampleAt(
      latitude: _telemetryData.latitude,
      longitude: _telemetryData.longitude,
      relativeAltitudeM: _telemetryData.relativeAltitudeM,
    );
  }

  /// 与主界面 HUD 节流解耦：在 [onDataUpdated] 入口采样，避免 UI 合并跳帧时漏记轨迹。
  void _recordFlightTrailSampleFromMainParserIfApplicable() {
    final parsed = _mavlinkParser.telemetryData;
    if (!_shouldApplyMainParserHudUpdate(parsed)) return;
    _recordFlightTrailSampleAt(
      latitude: parsed.latitude,
      longitude: parsed.longitude,
      relativeAltitudeM: parsed.relativeAltitude,
    );
  }

  bool _usbAutoParamRequestOnRecoverPending = false;
  int _usbMavlinkInitGeneration = 0;

  /// 用于 AUTO 模式切换时自动下载航点：上次的 custom_mode
  int? _lastCustomModeForAutoDownload;

  /// 上次在航点模式下触发下载的时间（防抖：60 秒内不重复下载）
  DateTime? _lastAutoModeDownloadTime;
  static const Duration _autoModeDownloadDebounce = Duration(seconds: 60);

  /// 为 true 时，重连后不自动请求参数列表（用于“根参数→重启→写第二批”流程，避免自动拉参覆盖正在写入的第二批）
  bool _suppressAutoParamRequest = false;
  void setSuppressAutoParamRequest(bool value) {
    if (_suppressAutoParamRequest != value) {
      _suppressAutoParamRequest = value;
      if (kDebugMode && value) debugPrint('📋 [参数列表] 已抑制自动拉参（写第二批流程中）');
    }
  }

  /// 写网络参数/重启期间为 true 时不根据 HEARTBEAT 更新锁定状态，等流程结束后再更新（避免误显示已解锁）
  bool _suppressLockStateUpdate = false;
  void setSuppressLockStateUpdate(bool value) {
    if (_suppressLockStateUpdate != value) {
      _suppressLockStateUpdate = value;
      if (value) {
        // 进入 suppress 时立即清除 armed 位，确保界面显示「已锁定」（双重保险：isArmedForDisplay 已会返回 false）
        _telemetryData.baseMode = _telemetryData.baseMode & ~0x80;
        _armedDebounceValue = null;
        _armedDebounceTime = null;
        _lastHeartbeatReceivedTime =
            null; // 促使重连后下一条 HEARTBEAT 被当作「首条」处理，清除 armed 位
        _mavlinkParser.adapterListener.clearArmedStateForSuppress(); // 同步清除 parser 侧，避免 parsed.baseMode 携带旧 armed 值
      } else {
        _lastHeartbeatReceivedTime = null;
      }
      // 立即通知 UI 重建，确保 suppress 变化时锁定状态显示立即更新（避免误显示已解锁）
      notifyListeners();
    }
  }

  // UI更新节流机制（优化：平衡响应速度和性能）
  DateTime? _lastUiUpdateTime;
  DateTime? _lastCriticalUpdateTime; // 关键数据单独的时间戳
  Timer? _pendingUiUpdateTimer;
  bool _hasPendingUpdate = false;
  int? _lastRequestedStreamHzForLog;

  /// 非关键 UI 刷新间隔（可由低性能模式拉长）
  Duration get _uiUpdateThrottle {
    if (FlightControlSettingsScope.isVisible.value &&
        !FlightControlSettingsScope.calibrationActive.value &&
        !_isLoadingParameters) {
      if (_isDtuCloudLink) {
        return AppPerformanceHints.fcSettingsUiTelemetryThrottleDtu;
      }
      if (_isMavlinkRemoteGuestLink) {
        return const Duration(milliseconds: 200);
      }
      return AppPerformanceHints.fcSettingsUiTelemetryThrottle;
    }
    if (_isDtuCloudLink) {
      return const Duration(milliseconds: 50);
    }
    if (_isMavlinkRemoteGuestLink) {
      return const Duration(milliseconds: 80);
    }
    return AppPerformanceHints.uiTelemetryThrottle;
  }

  /// 关键遥测刷新间隔（可由低性能模式拉长）
  Duration get _criticalUpdateThrottle {
    // 全量拉参期间 MAVLink 遥测仍在高频到达，沿用 16ms 会让订阅 Provider
    // 的页面接近 60fps 重建；加载结束后自动恢复原节流。
    if (_isLoadingParameters) {
      // USB 是低抖动高带宽链路，拉参期没必要把姿态 UI 压到 10fps
      // （旧值 100ms 是给弱链路的）。USB 放宽到 33ms≈30fps。
      if (_connectionService.currentType == ConnectionType.usb) {
        return const Duration(milliseconds: 33);
      }
      return AppPerformanceHints.uiTelemetryThrottle;
    }
    if (_isDtuCloudLink) {
      return const Duration(milliseconds: 16);
    }
    if (_isMavlinkRemoteGuestLink) {
      return const Duration(milliseconds: 33);
    }
    return AppPerformanceHints.criticalTelemetryThrottle;
  }

  // 参数加载期间的UI更新节流（独立的时间戳，避免与其他更新冲突）
  DateTime? _lastParamLoadUpdateTime;
  Timer? _paramLoadUpdateTimer;
  bool _hasPendingParamLoadUpdate = false;
  int _fcScreenRequestEpoch = 0;
  final Map<String, int> _fcScreenRequestGenerations = <String, int>{};

  /// CRSF 首帧是否已做过强制刷新（每次重新订阅时重置，保证连上后首帧立即显示）
  bool _crsfFirstFrameFlushed = false;

  /// 参数加载期间非关键 UI 的节流间隔：BLE 更保守；其余链路亦节流，避免每条 MAVLink 触发整树重建。
  Duration get _paramLoadUpdateThrottle {
    if (_connectionService.currentType == ConnectionType.bluetooth &&
        !_connectionService.isClassicBluetooth) {
      return const Duration(milliseconds: 1000);
    }
    return const Duration(milliseconds: 500);
  }

  /// 参数加载期间合并的非关键 UI 通知（与 [_paramLoadUpdateThrottle] 对齐）。
  void _throttleParamLoadNotifyListeners() {
    final now = DateTime.now();
    final throttle = _paramLoadUpdateThrottle;
    if (_lastParamLoadUpdateTime == null ||
        now.difference(_lastParamLoadUpdateTime!) >= throttle) {
      _lastParamLoadUpdateTime = now;
      _hasPendingParamLoadUpdate = false;
      _paramLoadUpdateTimer?.cancel();
      _paramLoadUpdateTimer = null;
      notifyListeners();
    } else {
      _hasPendingParamLoadUpdate = true;
      if (_paramLoadUpdateTimer == null || !_paramLoadUpdateTimer!.isActive) {
        final delay = throttle - now.difference(_lastParamLoadUpdateTime!);
        final actualDelay = delay > Duration.zero ? delay : Duration.zero;
        _paramLoadUpdateTimer = Timer(actualDelay, () {
          if (_hasPendingParamLoadUpdate) {
            _lastParamLoadUpdateTime = DateTime.now();
            _hasPendingParamLoadUpdate = false;
            _paramLoadUpdateTimer = null;
            notifyListeners();
          }
        });
      }
    }
  }

  // 参数列表请求防抖机制（避免频繁请求导致进度条闪烁）
  DateTime? _lastParamRequestTime;
  static const Duration _paramRequestDebounceIntervalDefault = Duration(
    seconds: 10,
  ); // 默认参数列表请求防抖间隔
  static const Duration _paramRequestDebounceIntervalUsbMp = Duration(
    seconds: 2,
  ); // USB 对齐 MP：缩短防抖，避免“点了没反应”

  // 性能监控定时器（每30秒打印一次性能报告）
  Timer? _performanceReportTimer;

  // 数据流定期重新请求定时器（每30秒重新请求一次，确保数据流不被飞控重置）
  Timer? _dataStreamRefreshTimer;

  bool get _isUsbConnection =>
      _connectionService.currentType == ConnectionType.usb;

  /// 经数传/UDP/TCP 等「非 DTU 云」链路，与 USB 同样做 index 补洞。
  bool get _isLocalRadioParamLink =>
      _isUsbConnection ||
      _connectionService.currentType == ConnectionType.udp ||
      _connectionService.currentType == ConnectionType.tcp;

  bool get _isLowBaudUsbForParamLoading {
    if (!_isUsbConnection) return false;
    final baud = _connectionService.currentUsbBaudrate;
    if (baud == null) return true;
    return baud <= 115200;
  }

  Duration get _paramRequestDebounceInterval => _isUsbConnection
      ? _paramRequestDebounceIntervalUsbMp
      : _isDtuCloudLink
      ? const Duration(seconds: 30)
      : _paramRequestDebounceIntervalDefault;

  // 阶段二：连接后 HEARTBEAT 统计窗口（选主设备）
  Timer? _heartbeatWindowTimer;
  final Map<String, int> _heartbeatCountForWindow = {};
  static const Duration _heartbeatWindowDuration = Duration(seconds: 4);

  /// MLRS 中继等常见非飞控 systemId；选主时若链路上还有其它 AUTOPILOT1 则排除。
  static const Set<int> _relaySystemIdsForHeartbeatSelection = {255, 57};

  // RC信号丢失检测
  DateTime? _lastRcChannelsTime;
  bool _rcSignalLost = false;

  // 兜底：通过STATUSTEXT识别RC failsafe（部分固件不更新RC_RECEIVER健康位时使用）
  DateTime? _lastRcFailsafeIndicationTime;
  static const Duration _rcFailsafeTextHold = Duration(seconds: 5);

  // MAVLink SYS_STATUS 传感器健康位：RC接收机（MAV_SYS_STATUS_SENSOR_RC_RECEIVER）
  // 参考 MAVLink common.xml 枚举 MAV_SYS_STATUS_SENSOR（RC_RECEIVER = 1<<16）
  static const int _mavSysStatusSensorRcReceiver = 1 << 16;

  bool _isRcReceiverReported(TelemetryData t) {
    const mask = _mavSysStatusSensorRcReceiver;
    // 对齐 Mission Planner：只有 present & enabled 同时为真，才认为该传感器“应当可用”
    return (t.sensorsPresent & mask) != 0 && (t.sensorsEnabled & mask) != 0;
  }

  bool _isRcReceiverUnhealthy(TelemetryData t) =>
      RcLinkHealth.isRcReceiverUnhealthy(t);

  bool _isRcFailsafeIndicatedNow() {
    final t = _lastRcFailsafeIndicationTime;
    if (t == null) return false;
    return DateTime.now().difference(t) <= _rcFailsafeTextHold;
  }

  void _markRcFailsafeIndicatedNow() {
    _lastRcFailsafeIndicationTime = DateTime.now();
  }

  /// 判断 custom_mode 是否为使用航点的模式（AUTO/GUIDED/RTL）
  /// 参考 telemetry_data.dart 中 flightMode 的 custom_mode 映射
  bool _isWaypointUsingMode(int customMode, int mavType) {
    int mode = customMode;
    if (mode > 0xFFFF) mode = customMode & 0xFFFF;
    const int mavTypeFixedWing = 1;
    const int mavTypeRover = 5;
    const int mavTypeGroundRover = 10;
    const int mavTypeSurfaceBoat = 11;
    if (mavType == mavTypeFixedWing) {
      return mode == 10 || mode == 11 || mode == 15; // AUTO, RTL, GUIDED
    }
    if (mavType == mavTypeRover ||
        mavType == mavTypeGroundRover ||
        mavType == mavTypeSurfaceBoat) {
      return mode == 10 || mode == 11 || mode == 15; // AUTO, RTL, GUIDED
    }
    if (mavType == 2) {
      return mode == 3 || mode == 4 || mode == 6; // AUTO, GUIDED, RTL
    }
    const int mavTypeCoaxial = 3;
    const int mavTypeHelicopter = 4;
    if (mavType == mavTypeCoaxial || mavType == mavTypeHelicopter) {
      return mode == 3 || mode == 4 || mode == 6; // AUTO, GUIDED, RTL
    }
    // 六轴/八轴等未单独列出的多旋翼机型，与 ArduCopter 模式号一致
    return mode == 3 || mode == 4 || mode == 6;
  }

  // 关键消息接收频率监控（用于诊断刷新频率问题）
  int _attitudeMessageCount = 0; // ATTITUDE消息计数
  DateTime? _attitudeMessageStartTime; // ATTITUDE消息统计开始时间
  double _attitudeMessageFrequency = 0.0; // ATTITUDE消息实际接收频率（Hz）
  Timer? _messageFrequencyReportTimer; // 消息频率报告定时器
  Timer? _postParamRealtimeWatchdogTimer; // 参数加载完成后的姿态频率兜底检查
  Timer? _adaptiveRealtimeRecoveryTimer; // 连接期间低频自适应恢复
  DateTime? _lastFrequencyAlertTime; // 最后一次频率告警时间（用于避免重复告警）

  // 主界面刷新数据统计（用于对比BLE接收和实际刷新）
  int _mainUiUpdateCount = 0; // 主界面实际刷新次数（onDataUpdated回调触发次数）
  int _mainUiCriticalUpdateCount = 0; // 主界面关键数据刷新次数（isCritical=true）
  int _mainUiParseUpdateCount = 0; // 解析层触发onDataUpdated次数（节流前）
  Map<int, int> _mainUiMessageCounts = {}; // 主界面相关消息的接收计数
  DateTime? _mainUiStatsStartTime; // 主界面统计开始时间
  Timer? _mainUiStatsReportTimer; // 主界面统计报告定时器
  static const bool _enableMainUiStatsReport = false;
  static const bool _enableAttitudeFrequencyReport = false;
  DateTime? _lastTelemetrySyncTime;
  bool _hasSkippedTelemetrySync = false;
  int _inboundPacketCount = 0; // 原始数据包接收计数（stream.listen）
  DateTime? _lastInboundPacketAt; // 最近一包原始数据到达时间
  DateTime? _lastCriticalDataAt; // 最近一次解析层关键数据回调时间（延迟统计起点）
  DateTime? _usbFirstInboundAt; // USB 链路首包到达时间（用于分段延迟排查）
  bool _usbFirstUiUpdateLogged = false;
  bool _lowLatencyParsePumpRunning = false; // 低时延模式：解析泵运行中
  /// 2026-11-30 G3-1：字节块保序队列。原实现用"最新包覆盖"丢弃中间字节块，
  /// 对 MAVLink 有状态字节流会打断解析器状态机，造成连续坏帧。改为有序队列：
  /// 字节全部按序喂入，积压时在「帧派发层」丢弃非关键帧（见 parser 的
  /// frameDropLevel），保证状态机连续 + UI 不过载。
  final Queue<List<int>> _lowLatencyPacketQueue = Queue<List<int>>();
  int _latencyDropPacketCount = 0; // 现改为"帧级丢弃计数"，字段名保留兼容
  int _frameDropLevel = 0; // 当前积压深度，>0 时 parser 丢弃非关键帧

  /// 2026-11-30 G3-3：mp_style 影子解析器（默认关闭，仅评估用）。
  /// 与线上 dart_mavlink 并行喂同一份字节，只统计不派发，用于对比
  /// 解帧成功率/重同步次数，决定后续是否切换到更健壮的 mp_style reader。
  static const bool _enableMpStyleShadow = false;
  MpStylePacketReader? _mpStyleShadow;
  DateTime? _lastLatencyDropLogAt;
  static const bool _enableLatencyDropLog = false;
  final List<int> _uiLatencySamplesMs = []; // 端到端延迟采样（包到UI刷新）
  static const int _maxUiLatencySamples = 400;

  /// 设置界面输入框有焦点时，节流 onDataUpdated 避免主线程被占满导致 Android ANR
  DateTime? _lastNotifyWhenSettingsFocused;
  static const Duration _settingsFocusThrottle = Duration(milliseconds: 500);

  /// 解锁状态防抖：MLRS 等高频蓝牙下 HEARTBEAT 可能丢包/乱序导致 base_mode 瞬时错误，造成“已锁定/已解锁”来回跳
  /// 仅当新状态持续稳定超过此时间才更新 UI 上的锁定状态
  static const Duration _armedDebounceDuration = Duration(milliseconds: 300);
  bool? _armedDebounceValue; // 待确认的 armed 值 (true=已解锁)
  DateTime? _armedDebounceTime;

  /// 上次收到 HEARTBEAT 的时间；用于“长时间无 HEARTBEAT 后第一条忽略解锁位”（飞控重启但连接未断开）
  DateTime? _lastHeartbeatReceivedTime;

  /// 缩短至 3 秒以覆盖快启飞控（部分飞控 3~4 秒即完成重启）
  static const Duration _heartbeatGapForArmedClear = Duration(seconds: 5);

  /// 锁定状态日志节流：仅当Apply值/首包/suppress 变化或距上次打印超过此时长才打印，避免每条 HEARTBEAT 刷屏
  int? _lastLockStateLogApplied;
  bool? _lastLockStateLogFirstAfterGap;
  bool? _lastLockStateLogSuppress;
  DateTime? _lastLockStateLogTime;
  static const Duration _lockStateLogThrottle = Duration(seconds: 5);

  // 主界面相关的消息ID（用于统计）
  static const List<int> _mainUiMessageIds = [
    30, // ATTITUDE - 地平仪
    1, // SYS_STATUS - 电压、电流等状态栏
    24, // GPS_RAW_INT - GPS信息
    33, // GLOBAL_POSITION_INT - GPS位置
    74, // VFR_HUD - 速度、高度等
    147, // BATTERY_STATUS - 电池状态
    65, // RC_CHANNELS - RC通道
  ];

  // 华为设备检测缓存
  bool? _isHuaweiDeviceCache;
  final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();

  // STATUS_TEXT多部分消息拼接缓存
  // key: messageId (uint16), value: Map<chunkSeq, text>
  final Map<int, Map<int, String>> _statusTextChunks = {};
  final Map<int, int> _statusTextSeverity = {}; // 保存每个消息的severity
  final Map<int, DateTime> _statusTextTimestamps = {}; // 保存每个消息的时间戳（用于超时清理）
  static const Duration _statusTextTimeout = Duration(
    seconds: 5,
  ); // 5秒超时，如果5秒内没有收到新片段，清除缓存

  // 参数加载相关
  // 参考：AGC/android工程 MainActivity.java 第129-136行
  bool _isLoadingParameters = false;

  /// 尾包 index 补洞阶段：仍显示加载，但不再把数据流压到 4Hz
  bool _paramBackgroundGapFill = false;
  int _parameterCount = 0; // 参数总数
  int _parameterLoaded = 0; // 已接收参数数量

  /// 参数同步阶段。MAVFTP 下载 param.pck 期间没有 PARAM_VALUE 到达，
  /// 必须单独上报下载进度，否则同步条会一直停在 1% 直到文件一次性解码完成。
  ParamSyncStage _paramSyncStage = ParamSyncStage.idle;
  int _ftpParamDownloadPercent = -1; // -1 表示尚无 FTP 进度回调
  /// 整包重试中的提示文案（如「重试 2/3 · 读块 32B」）。
  /// 重试时进度条会停在上一轮的数字上，不给文字说明就会像「卡死」。
  String? _ftpRetryNote;
  /// 本轮最近一次成功下载的 param.pck 字节。解码失败时先留住，用来判断
  /// 重下是否真的拿到了不同内容（相同内容说明不是丢包，重试没有意义）。
  Uint8List? _lastParamPckBytes;
  /// 快速路径失败、已切回逐条拉参的原因，供同步条显示。
  String? _paramPckFallbackReason;

  /// 整包下载看门狗（2026-12-10）。
  ///
  /// 现场反馈部分电脑上 MAVFTP 时好时坏：Open 过了、读了一半就再也不涨，
  /// 旧逻辑要等整条预算（有线 26s / 慢速串口 45s）耗尽才回退，用户只看到
  /// 「卡在某个百分比」。这里按 [ParamPckPolicy] 的窗口盯「进入读取」和
  /// 「进度停滞」，超了就主动中止本次整包、立刻改走逐条。
  Timer? _paramPckWatchdog;
  DateTime _paramPckAttemptStartedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _paramPckReadingStartedAt;
  DateTime? _paramPckLastProgressAt;

  /// 最后一次收到任何 FTP 响应（数据/NAK/EOF/Open ACK）的时间。
  /// 协议自愈（重试、补洞、重开 session）期间百分比不动，但链路有响应，
  /// 看门狗必须靠这个续命，不能把「正在恢复」误判成「停滞」。
  DateTime? _paramPckLastActivityAt;
  int _paramPckLastPercent = -1;
  bool _paramPckAbortedByWatchdog = false;
  // 丢包自愈已下沉到 burst 层（从最早的洞重开 burst），整次重试只用来
  // 兜「Open/链路基线」失败。
  //
  // 按链路给不同次数：慢链路（BLE/经典蓝牙/4G）重试一次值得（第二次常成功）；
  // 有线/网络链路（USB/TCP/UDP）逐条回退很快，再花十几秒重试整包不划算。
  int get _paramPckMaxFetchAttempts =>
      ParamPckPolicy.fetchAttemptsFor(_paramPckLink);

  /// 当前链路在整包拉参里的分类。
  ///
  /// 2026-12-01：取消「经典蓝牙跳过整包」的旧策略——所有链路统一先试
  /// `@PARAM/param.pck`，由 [ParamPckPolicy] 按链路给读块与预算。
  ParamPckLink get _paramPckLink {
    if (_isClassicBtTelemetryLink) return ParamPckLink.classicBt;
    if (_isBleConnection) return ParamPckLink.ble;
    return ParamPckLink.wired;
  }

  /// 整包策略记忆用的设备名（BLE 与 SPP 共用同一套机型 key）。
  String? get _paramPckDeviceName {
    if (_isBleConnection) return _connectionService.bluetoothDeviceName;
    if (_isClassicBtTelemetryLink) {
      return _connectionService.classicBluetoothDisplayName;
    }
    return null;
  }
  // 单次 FTP 往返超时。
  // 2026-12-05 真机日志（iPhone Air + AET-405A-ble）：流水线读到 1920B 后，
  // 飞控下一包响应偶发延迟超过 3s，被判超时 → 三次 attempt 全失败 → 回退逐条。
  // 实测 BLE 上 FTP 往返正常几十毫秒，但和 SET_MESSAGE_INTERVAL(511) 命令、
  // PARAM_VALUE 回包争抢带宽时会瞬时长尾；3s 太贴边，放宽到 8s 吸收长尾。
  static const Duration _paramPckRequestTimeout = Duration(seconds: 8);
  // 总预算按链路给，见 ParamPckPolicy.budgetFor（有线/网络 26s）。
  static const Duration _paramPckRetryDelay = Duration(milliseconds: 250);
  DateTime? _lastParamReceivedTime; // 最后一次收到参数的时间
  DateTime? _lastParamProgressTime; // 最后一次参数进度前进时间（仅全量进度前进时更新）
  int _lastStoredParamCount = 0; // 上次检查时存储的参数数量（用于检测参数是否还在增长）
  DateTime? _lastParamCountCheckTime; // 上次检查参数数量的时间
  Timer? _paramLoadTimeoutTimer; // 参数加载超时检查定时器
  DateTime? _paramLoadStartTime; // 参数加载开始时间（用于最大等待判断，避免 BLE 无限等待）
  static const int _paramLoadMaxWaitSeconds = 90; // 参数加载最大等待秒数
  // 全量拉参目标是飞控，真实参数总数至少数十个。低于该值的 param_count（如中继/外设
  // 回包常见的 1）不可当作全量总数，否则会「存储数≥总数」提前判定完成（表现为「全部参数只有1」）。
  static const int _minPlausibleFullParamCount = 30;
  static const int _paramStallRetryCooldownSeconds = 4; // 参数停滞后补发请求最小间隔
  static const int _paramStallRetryMaxCount = 2; // MP 风格：整表最多补发两次
  DateTime? _lastParamStallRetryTime; // 上次因停滞补发 PARAM_REQUEST_LIST 的时间
  int _paramStallRetryCount = 0; // 本轮参数拉取已补发次数
  int _paramLoadSessionId = 0;
  DateTime? _paramDownloadStartAt; // 参数下载请求发起时间（用于基线对比）
  DateTime? _paramFirstValueAt; // 首个参数到达时间
  DateTime? _paramLastRateLogAt; // 参数写入速率日志节流
  int _paramRateSnapshotCount = 0; // 上次速率日志时参数数量
  DateTime? _paramSlowWindowWarnAt; // 参数窗口吞吐过低告警节流
  DateTime? _lastByNameParamResponseLogAt; // 按名回应日志节流
  DateTime? _lastParamLoadCompleteTime; // 上次全量参数加载完成时间（防自动重连重复拉参）
  /// 4G 数传在「全部参数」页手动全量拉参完成后为 true；子页可直接读缓存，不必再按 manifest 分批拉参。
  bool _dtuFullParameterCacheReady = false;
  static const Duration _autoParamReloadCooldownAfterComplete = Duration(
    seconds: 45,
  );
  final Set<String> _deferredParamReadNames = {}; // 参数全量加载期间暂存的按名请求
  /// 4G 数传飞控设置子页按名拉参：待回包参数名（大写）。
  final Set<String> _pendingFcScreenParamNames = {};
  int _fcScreenParamLoadTotal = 0;
  Timer? _fcScreenParamLoadTimeoutTimer;
  // 按页按名拉参正常 1~2 秒就回齐；8 秒还缺就是飞控根本不发这些名字
  // （手册里写了但固件没实现，或者拼写不一致）。
  // 旧值 45 秒 + 每次入队重置计时器 → 用户连续点几个子页就永远等不到结束，
  // 返回设备页还挂着"正在加载参数"。
  static const Duration _fcScreenParamLoadTimeout = Duration(seconds: 8);

  /// 按名补参的重试计数（名字 → 已自动请求次数）。达到上限后不再自动请求，
  /// 避免 BLE 丢包导致每次进子页都重新拉参、页面反复显示"正在同步参数"。
  final Map<String, int> _fcScreenParamAttempts = <String, int>{};
  static const int _kFcScreenParamMaxAttempts = 2;
  bool _deferAutopilotVersionRequest = false; // 参数加载期间延后 AUTOPILOT_VERSION 请求
  bool _deferMissionDownloadRequest = false; // 参数加载期间延后任务下载请求
  bool _videoStreamInfoRequested = false;
  Set<int> _receivedParamIndices =
      {}; // 已收到的 param_index 集合，用于 BLE 缺失参数按 index 补拉
  List<int> _bleGapFillMissingIndices = [];
  int _bleGapFillNextIndex =
      0; // 下一个要请求的缺失 index 在 _bleGapFillMissingIndices 中的下标
  int _bleGapFillRequestCount = 0; // 已发送的 PARAM_REQUEST_READ 数量
  Timer? _bleGapFillTimer;
  Timer? _backgroundParamGapFillTimer;

  /// 逐条兜底「按 index 补拉」阶段的硬截止时间（2026-12-18）。
  ///
  /// 现场截图卡在 83% 的根因之一：补拉要按 2 个/120ms 发请求、最多 16 轮，
  /// 一轮无新参数还要等 45~60s 才判超时，最坏能停在 83% 十几分钟。
  /// 这里给整个补拉阶段 25s 预算：到点立刻按当前已收到的参数完成加载，
  /// 剩余的交给后台补拉（[_startBackgroundParamGapFill]）慢慢补。
  DateTime? _bleGapFillDeadline;
  static const Duration _bleGapFillPhaseBudget = Duration(seconds: 25);
  static const int _bleGapFillMaxRequests = 1600;
  static const int _bleGapFillTimeoutSecondsDefault = 45;
  static const int _bleGapFillTimeoutSecondsIos = 60;
  static const int _bleGapFillIntervalMsDefault = 90;
  static const int _bleGapFillIntervalMsIos = 160;
  static const int _usbGapFillMaxRequests = 1800;
  static const int _usbGapFillTimeoutSeconds = 24;
  static const int _usbGapFillIntervalMs = 22;

  /// 曾收到 `MAV_COMP_ID_AUTOPILOT1`（comp=1）的 HEARTBEAT 时记录，供 PARAM_* 定向到真实飞控。
  /// MLRS 等中继常以 255/6 心跳覆盖「当前 sysid」，若向其发 PARAM_REQUEST_LIST 可能只收到极少 STAT_*。
  int _autopilotParamListSystemId = 0;
  int _autopilotParamListComponentId = 0;

  /// 全量拉参期间锁定的目标，避免多 SYSID 心跳把过滤目标改飞。
  int _paramLoadLockedSystemId = 0;
  int _paramLoadLockedComponentId = 0;

  // HEARTBEAT等待相关（用于确保参数请求时systemId/componentId已正确设置）
  bool _hasReceivedHeartbeat = false; // 标记是否已收到有效的HEARTBEAT消息
  Timer? _heartbeatWaitTimer; // HEARTBEAT等待超时定时器
  Function()? _pendingParamRequest; // 等待HEARTBEAT后执行的参数请求回调
  bool _heartbeatParamWaitArmed = false; // 防止「等待 HEARTBEAT」路径同步重入刷屏

  /// SR 分级等待参数表的重试计数（上限见 _applyTieredStreamRatesToNonUsbPorts）
  int _srTierRetryCount = 0;

  /// HL-only 链路：无标准 HEARTBEAT 时自动发送 MAV_CMD_CONTROL_HIGH_LATENCY(1)
  Timer? _hlOnlyDetectionTimer;
  bool _hlActivateSent = false;
  static const Duration _hlOnlyGracePeriod = Duration(seconds: 4);

  int get _bleGapFillTimeoutSeconds => Platform.isIOS
      ? _bleGapFillTimeoutSecondsIos
      : _bleGapFillTimeoutSecondsDefault;

  int get _bleGapFillIntervalMs =>
      Platform.isIOS ? _bleGapFillIntervalMsIos : _bleGapFillIntervalMsDefault;

  bool get _isBleConnection =>
      _connectionService.currentType == ConnectionType.bluetooth &&
      !_connectionService.isClassicBluetooth;

  bool get _isAppleBleConnection =>
      _isBleConnection && (Platform.isIOS || Platform.isMacOS);

  /// 当前链路在"带宽预算"这一层的分类。
  ///
  /// 只回答"这条链路能承受多少"，不关心传输实现细节；
  /// 具体分配规则见 [LinkStreamBudget]。
  LinkKind get _linkKind {
    switch (_connectionService.currentType) {
      case ConnectionType.bluetooth:
        return _connectionService.isClassicBluetooth
            ? LinkKind.spp
            : LinkKind.ble;
      case ConnectionType.dtuCloud:
      case ConnectionType.dtuLocator:
        return LinkKind.dtuCloud;
      case ConnectionType.usb:
        return LinkKind.usb;
      case ConnectionType.tcp:
      case ConnectionType.udp:
      case ConnectionType.mavlinkRemote:
      case ConnectionType.none:
        return LinkKind.network;
    }
  }

  /// BLE 单包有效载荷。
  ///
  /// Android 协商 512、iOS 固定 185，都够用；但 Windows 走独立的 win_ble
  /// 服务，没有 `_bluetoothDevice`，`bluetoothMtu` 会兜底成 23 ——
  /// 那不是真实协商值，而是"拿不到"。这种情况按最窄链路处理，
  /// 避免按 512 配置、实际被拆包拆到丢帧。
  int get _linkMtu {
    if (!_isBleConnection) return 512;
    // Windows 走独立的 win_ble 服务，没有 `_bluetoothDevice`，`bluetoothMtu`
    // 会兜底成 23 —— 那不是协商值，而是"拿不到"。上层按 < 64 处理，
    // 自动落到保守档位；等 win_ble 能上报真实 MTU 后这里无需改动。
    return _connectionService.bluetoothMtu;
  }

  /// 当前链路 + 飞控类型 → 目标消息预算。
  ///
  /// 用户手动限速（"遥测速率"设置）优先于自动判定，对齐 Mission Planner
  /// 可调速率的习惯；拉参期间走专门的极简预算，把带宽让给 FTP。
  LinkStreamBudget _resolveStreamBudget({bool paramLoading = false}) {
    final userHz = _userTelemetryStreamHz;
    // 慢速串口不能沿用 LinkKind.usb 的 50Hz：那是给 USB CDC 直连的。
    // 用户手动指定 > 0 时仍以用户为准（对齐 Mission Planner 可调速率）。
    final autoHz = _isSlowSerialLink ? _slowSerialAttitudeHz : null;
    return LinkStreamBudget.resolve(
      kind: _linkKind,
      autopilot: _telemetryData.autopilotType,
      mtu: _linkMtu,
      mavType: _telemetryData.mavType,
      paramLoading: paramLoading,
      overrideAttitudeHz: userHz > 0 ? userHz.toDouble() : autoHz,
      appleBle: _isAppleBleConnection && !paramLoading,
    );
  }

  String? get _paramLoadPerformanceScenario {
    if (_isBleConnection) return PerformanceMonitor.scenarioParamLoadBle;
    if (_isUsbConnection) return PerformanceMonitor.scenarioParamLoadUsb;
    return null;
  }

  void _recordParamLoadEvent(String event, [int count = 1]) {
    final scenario = _paramLoadPerformanceScenario;
    if (scenario == null) return;
    PerformanceMonitor().recordScenarioEvent(scenario, event, count);
  }

  // 命令执行相关（完全移植自Android工程）
  // 用于跟踪命令执行状态和超时处理
  int? _pendingCommand; // 待确认的命令ID
  DateTime? _commandSentTime; // 命令发送时间
  Timer? _commandTimeoutTimer; // 命令超时检查定时器
  static const Duration _commandTimeout = Duration(seconds: 3); // 命令超时时间（3秒）

  // 错误消息防抖机制（避免重复显示相同的错误消息）
  String? _lastErrorMessage;
  DateTime? _lastErrorTime;
  static const Duration _errorDebounceInterval = Duration(
    seconds: 3,
  ); // 错误消息防抖间隔（3秒）

  // 成功消息防抖机制（避免重复显示相同的成功消息）
  String? _lastSuccessMessage;
  DateTime? _lastSuccessTime;
  static const Duration _successDebounceInterval = Duration(
    seconds: 3,
  ); // 成功消息防抖间隔（3秒）

  // 参数存储（完全移植自Android工程）
  final Map<String, double> _parameters = {};
  // 参数类型存储（用于格式化显示）
  final Map<String, int> _parameterTypes = {};

  // 罗盘校准进度Stream（用于直接传递MAG_CAL_PROGRESS消息）
  // 参考：Mission Planner ConfigHWCompass.cs timer1_Tick方法
  final StreamController<Map<String, dynamic>> _compassCalProgressController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get compassCalProgressStream =>
      _compassCalProgressController.stream;

  /// ArduPilot 六面加速度计校准：飞控 COMMAND_LONG(42429) 姿态提示
  final StreamController<int> _accelCalVehiclePosController =
      StreamController<int>.broadcast();
  Stream<int> get accelCalVehiclePosStream =>
      _accelCalVehiclePosController.stream;

  TelemetryData get telemetryData => _telemetryData;

  /// UOM 调度专用快照（避免调用方直接持有可变引用）。
  TelemetryData getUomTelemetrySnapshot() {
    final snap = TelemetryData();
    snap.copyFrom(_telemetryData);
    snap.systemTimeUnix = _telemetryData.systemTimeUnix;
    snap.systemTimeBootMs = _telemetryData.systemTimeBootMs;
    snap.courseOverGround = _telemetryData.courseOverGround;
    snap.gpsEph = _telemetryData.gpsEph;
    snap.gpsEpv = _telemetryData.gpsEpv;
    snap.flightControllerId = _telemetryData.flightControllerId;
    return snap;
  }

  /// 界面显示用：参数导入/重启期间 suppress 时一律显示「已锁定」，避免误显示「已解锁」
  bool get isArmedForDisplay =>
      _suppressLockStateUpdate ? false : _telemetryData.isArmed;
  bool get isConnected => _connectionService.isConnected;
  ConnectionStatus get connectionStatus => _connectionService.status;
  // CRSF协议不支持参数请求，不显示进度条
  bool get isLoadingParameters {
    if (isCrsfProtocol) {
      return false;
    }
    return _isLoadingParameters;
  }

  /// 当前是否为 4G 数传链路。
  bool get isDtuCloudLink => _isDtuCloudLink;

  /// 4G 数传已在「全部参数」完成一次全量拉参；飞控设置子页应直接使用 [parameters] 缓存。
  bool get dtuFullParameterCacheReady =>
      _isDtuCloudLink && _dtuFullParameterCacheReady;

  /// 飞控设置子页按 manifest 按需拉参（4G 数传、BLE）；连接时 BLE 仍会自动全量拉参。
  bool get isFcScreenManifestParamLink => _isDtuCloudLink || _isBleConnection;

  /// 飞控设置子页按 manifest 分批按名拉参中（4G / BLE；不含全量 PARAM_REQUEST_LIST）。
  bool get isLoadingFcScreenParameters {
    if (isCrsfProtocol) {
      return false;
    }
    if (!_usesFcScreenManifestParams) return false;
    return _pendingFcScreenParamNames.isNotEmpty;
  }

  /// 子页按名拉参进度（0.0–1.0）；无进行中的子页拉参时为 0。
  double get fcScreenParamLoadProgress {
    if (_fcScreenParamLoadTotal <= 0) return 0.0;
    final done = _fcScreenParamLoadTotal - _pendingFcScreenParamNames.length;
    return (done / _fcScreenParamLoadTotal).clamp(0.0, 1.0);
  }

  /// UI 是否应显示参数加载中（USB/蓝牙等：全量；4G：全量或子页按名）。
  ///
  /// 注意：**少量缺参补拉不算"加载中"**。
  /// BLE 链路上个别 PARAM_VALUE 会丢包，全量拉参结束后缓存里仍缺几个名字，
  /// 每次进子页都会补拉这几个；若照常显示整页"正在加载参数"，用户就会以为
  /// "参数又要重新拉一遍"（蓝牙比 USB 明显）。参数基本齐全时改为静默补拉。
  bool get isFcParamsLoadingForUi =>
      isLoadingParameters ||
      (!_dtuFullParameterCacheReady &&
          isLoadingFcScreenParameters &&
          (_parameters.length < 200 ||
              _pendingFcScreenParamNames.length >=
                  _kFcScreenParamOverlayMinNames));

  /// 补拉多少个参数才值得弹整页加载遮罩。
  static const int _kFcScreenParamOverlayMinNames = 8;

  /// 用户取消全量/子页参数同步：保留已收到的参数缓存，恢复实时数据流。
  void cancelParameterLoad() {
    if (!_isLoadingParameters && _pendingFcScreenParamNames.isEmpty) {
      return;
    }

    _paramLoadSessionId++;
    _paramLoadTimeoutTimer?.cancel();
    _paramLoadTimeoutTimer = null;
    _bleGapFillTimer?.cancel();
    _bleGapFillTimer = null;
    _backgroundParamGapFillTimer?.cancel();
    _backgroundParamGapFillTimer = null;
    _paramLoadUpdateTimer?.cancel();
    _paramLoadUpdateTimer = null;
    _hasPendingParamLoadUpdate = false;
    _postParamRealtimeWatchdogTimer?.cancel();
    _postParamRealtimeWatchdogTimer = null;
    _heartbeatWaitTimer?.cancel();
    _heartbeatWaitTimer = null;
    _heartbeatParamWaitArmed = false;
    _pendingParamRequest = null;

    _clearFcScreenParamLoadState();
    _deferredParamReadNames.clear();

    final wasFullLoad = _isLoadingParameters;
    _paramSyncStage = ParamSyncStage.idle;
    _ftpParamDownloadPercent = -1;
    _isLoadingParameters = false;
    _paramBackgroundGapFill = false;
    _paramLoadLockedSystemId = 0;
    _paramLoadLockedComponentId = 0;
    _lastParamLoadCompleteTime = DateTime.now();

    final scenario = _paramLoadPerformanceScenario;
    if (scenario != null && wasFullLoad) {
      PerformanceMonitor().stopScenario(scenario);
      _recordParamLoadEvent('cancelled_by_user');
    }

    if (wasFullLoad) {
      _alertService.addAlert(6, AppText.ui('已取消参数加载'), 'SYSTEM');
      debugPrint('⏹️ [参数列表] 用户取消加载，已保留 ${_parameters.length} 个参数缓存');
    }

    notifyListeners();

    if (!_connectionService.isConnected || !wasFullLoad) {
      return;
    }

    _recoverRealtimeStreams('param_load_cancelled');
    _drainDeferredLinkRequestsAfterParamLoad();

    Future.delayed(const Duration(milliseconds: 350), () {
      if (_connectionService.isConnected && !_isLoadingParameters) {
        _recoverRealtimeStreams('param_load_cancelled_retry_350ms');
      }
    });
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!_connectionService.isConnected || _isLoadingParameters) return;
      _recoverRealtimeStreams('param_load_cancelled_retry_1200ms');
      _drainDeferredLinkRequestsAfterParamLoad();
    });
  }

  /// 获取MAVLink适配器监听器（用于任务服务连接）
  MavlinkAdapterListener get mavlinkAdapterListener {
    final connectionId = _activeDisplayVehicle?.connectionId;
    return connectionId == null
        ? _mavlinkParser.adapterListener
        : (_secondaryParsers[connectionId]?.adapterListener ??
              _mavlinkParser.adapterListener);
  }

  /// 单机版任务目标始终走主连接。
  String? _connectionIdForVehicle(int systemId, int componentId) => null;

  /// 任务上传/下载用目标 systemId：主界面绑定载具优先，其次手动覆盖，再从解析器/遥测获取。
  int get missionTargetSystemId {
    final sel = _activeDisplayVehicle;
    if (sel != null) return sel.systemId;
    final (ovSys, _) = _storageService.getMissionTargetOverrides();
    if (ovSys > 0) return ovSys;
    final parser = _mavlinkParser.telemetryData;
    int sys = parser.systemId;
    if (sys <= 0) sys = _telemetryData.systemId;
    if (sys <= 0)
      sys = _mavlinkParser.mavLinkDataDecoder.getLastHeartbeatSystemId();
    if (kDebugMode && sys > 1) {
      debugPrint(
        '📡 [MissionTarget] 使用非默认 systemId=$sys（parser=${parser.systemId}, telemetry=${_telemetryData.systemId}, decoder=${_mavlinkParser.mavLinkDataDecoder.getLastHeartbeatSystemId()}）',
      );
    }
    return sys;
  }

  /// 任务上传/下载用目标 componentId：主界面绑定载具优先，其次手动覆盖，再从解析器/遥测获取。
  int get missionTargetComponentId {
    final sel = _activeDisplayVehicle;
    if (sel != null) return sel.componentId;
    final (_, ovComp) = _storageService.getMissionTargetOverrides();
    if (ovComp > 0) return ovComp;
    final parser = _mavlinkParser.telemetryData;
    int comp = parser.componentId;
    if (comp <= 0) comp = _telemetryData.componentId;
    if (comp <= 0)
      comp = _mavlinkParser.mavLinkDataDecoder.getLastHeartbeatComponentId();
    return comp;
  }

  String? get missionTargetConnectionId => _activeDisplayVehicle?.connectionId;

  bool _isEnvelopeForActiveTarget(MavlinkEnvelope<Object> envelope) {
    final selected = _activeDisplayVehicle;
    final systemId = selected?.systemId ?? missionTargetSystemId;
    final componentId = selected?.componentId ?? missionTargetComponentId;
    final connectionId = selected?.connectionId;
    return envelope.sourceSystem == systemId &&
        envelope.sourceComponent == componentId &&
        envelope.linkScope == (connectionId ?? MavlinkLinkScope.primary);
  }

  /// 参数接收专用过滤：必须对准飞控 AUTOPILOT1，不能被中继/GCS 心跳的 component 污染。
  ///
  /// 若用 [missionTargetComponentId]（常被最后一条心跳覆盖成 6/191/255），
  /// 会把飞控 `PARAM_VALUE` 全部丢掉，界面只剩偶发进库的个别参数（如 STAT_RUNTIME）。
  bool _isEnvelopeForParamReception(MavlinkEnvelope<Object> envelope) {
    const mavCompIdAutopilot1 = 1;
    final connectionId = _activeDisplayVehicle?.connectionId;
    final linkOk =
        envelope.linkScope == (connectionId ?? MavlinkLinkScope.primary);
    if (!linkOk) return false;

    // 全量拉参进行中：只收锁定目标，避免多 SYSID 交错 PARAM_VALUE 污染进度条。
    if (_isLoadingParameters &&
        _paramLoadLockedSystemId > 0 &&
        _paramLoadLockedComponentId > 0) {
      if (envelope.sourceSystem != _paramLoadLockedSystemId) {
        return false;
      }
      // 飞控参数始终在 AUTOPILOT1；若锁定目标被中继心跳污染成非 1，仍收 comp=1 回包。
      if (envelope.sourceComponent == mavCompIdAutopilot1) {
        return true;
      }
      return envelope.sourceComponent == _paramLoadLockedComponentId;
    }

    final (targetSys, targetComp) = _mavlinkParamCommandTarget();
    if (targetSys > 0 && targetComp > 0) {
      return envelope.sourceSystem == targetSys &&
          envelope.sourceComponent == targetComp;
    }

    // 尚无明确目标时，宁可接受 AUTOPILOT1，也不要用被污染的 GCS/中继 component
    if (envelope.sourceSystem > 0 &&
        envelope.sourceComponent == mavCompIdAutopilot1) {
      return true;
    }

    return false;
  }

  /// 手动设置任务目标 ID（用于 MLRS 等下行为 1/1、上行需 57/1 的场景）。传 0 表示恢复自动。
  Future<void> setMissionTargetOverride(int systemId, int componentId) async {
    if (systemId > 0 && componentId > 0) {
      final componentIdNorm = componentId > 0 ? componentId : 1;
      final connectionId = _connectionIdForVehicle(systemId, componentIdNorm);
      _activeDisplayVehicle = _ActiveDisplayVehicle(
        connectionId: connectionId,
        systemId: systemId,
        componentId: componentIdNorm,
      );
      await _applyActiveDisplayVehicle();
      return;
    }
    _activeDisplayVehicle = null;
    await _storageService.setMissionTargetOverrides(0, 0);
    await _storageService.setDisplayVehicleConnectionId(null);
    _currentVehicleId = null;
    _connectionService.currentVehicleId = null;
    _mavlinkParser.disableFiltering();
    _telemetryData.copyFrom(_mavlinkParser.telemetryData);
    notifyListeners();
  }

  /// 新连接建立时重置载具/SYSID 会话（USB 快速重插等可能收不到 disconnected）。
  /// 避免换连另一架 SYSID 飞机仍沿用上一台的选中、拉参目标与多机缓存。
  void _resetVehicleSessionOnConnect() {
    debugPrint('🔄 [连接] 重置载具/SYSID 会话（换机/快速重插后重新识别）');
    _hasReceivedHeartbeat = false;
    _heartbeatWaitTimer?.cancel();
    _heartbeatWaitTimer = null;
    _pendingParamRequest = null;
    _heartbeatParamWaitArmed = false;
    _heartbeatWindowTimer?.cancel();
    _heartbeatWindowTimer = null;
    _heartbeatCountForWindow.clear();
    _mavlinkParser.adapterListener.onHeartbeatSeen = null;
    _activeDisplayVehicle = null;
    _currentVehicleId = null;
    _connectionService.currentVehicleId = null;
    _autopilotParamListSystemId = 0;
    _autopilotParamListComponentId = 0;
    _paramLoadLockedSystemId = 0;
    _paramLoadLockedComponentId = 0;
    _mavlinkParser.adapterListener.clearKnownDeviceIds();
    _mavlinkParser.disableFiltering();
    _telemetryData.systemId = 0;
    _telemetryData.componentId = 0;
    _mavlinkParser.telemetryData.systemId = 0;
    _mavlinkParser.telemetryData.componentId = 0;
    MavlinkNetwork.instance.clear(all: true);
    _secondaryTelemetryMeta.clear();
    unawaited(_storageService.setMissionTargetOverrides(0, 0));
    unawaited(_storageService.setDisplayVehicleConnectionId(null));
    _parameterCount = 0;
    _parameterLoaded = 0;
    _parameters.clear();
    _parameterTypes.clear();
    _lastParamLoadCompleteTime = null;
    _dtuFullParameterCacheReady = false;
    _forceResetParameterLoadStateOnly();
  }

  /// 主连接解析器当前看到的 systemId。
  int get primaryLinkSystemId {
    final parser = _mavlinkParser.telemetryData.systemId;
    if (parser > 0) return parser;
    return _mavlinkParser.mavLinkDataDecoder.getLastHeartbeatSystemId();
  }

  /// 将 [_activeDisplayVehicle] 应用到主界面遥测、解析过滤、任务/指令目标与数据流请求。
  Future<void> _applyActiveDisplayVehicle({
    bool allowAutomaticParameterLoad = true,
  }) async {
    final sel = _activeDisplayVehicle;
    if (sel == null) return;

    // 参数下载状态是当前视图级的单事务。切换 SYSID 时继续沿用旧事务会让
    // 新载具页面显示旧载具的参数，且旧目标锁会阻止新目标自动拉参。
    if (_isLoadingParameters &&
        _paramLoadLockedSystemId > 0 &&
        (_paramLoadLockedSystemId != sel.systemId ||
            _paramLoadLockedComponentId != sel.componentId)) {
      debugPrint(
        '⏹️ [参数列表] 切换载具，终止旧目标 '
        '$_paramLoadLockedSystemId/$_paramLoadLockedComponentId 的拉参事务',
      );
      _forceResetParameterLoadStateOnly();
    }

    _resetHudStateOnVehicleSwitch();
    _hasReceivedHeartbeat = true;
    if (sel.componentId == 1 || sel.componentId <= 0) {
      _autopilotParamListSystemId = sel.systemId;
      _autopilotParamListComponentId = 1;
    }
    await _storageService.setMissionTargetOverrides(
      sel.systemId,
      sel.componentId,
    );
    await _storageService.setDisplayVehicleConnectionId(sel.connectionId);
    _missionService.setTarget(
      sel.systemId,
      sel.componentId,
      connectionId: sel.connectionId,
    );
    // 全量拉参进行中不要用另一架的缓存清空当前进度
    if (!_isLoadingParameters) {
      _hydrateParameterViewFromVehicle(sel);
    }
    if (allowAutomaticParameterLoad) {
      // 恢复保存目标时会置位 HEARTBEAT 标志；必须冲刷连接阶段挂起的拉参，
      // 否则单飞控连接会一直不自动拉全。
      if (_pendingParamRequest != null) {
        _flushPendingParamRequest(
          reason: 'apply_display_vehicle_${sel.systemId}/${sel.componentId}',
        );
      } else {
        _ensureFullParameterListIfSparse(
          reason: 'apply_display_vehicle_${sel.systemId}/${sel.componentId}',
        );
      }
    } else {
      // 主界面 SYS ID 下拉只切换遥测和命令目标，不得触发或冲刷参数请求。
      _pendingParamRequest = null;
      _heartbeatWaitTimer?.cancel();
      _heartbeatWaitTimer = null;
      _heartbeatParamWaitArmed = false;
    }

    if (sel.connectionId != null) {
      _currentVehicleId = sel.connectionId;
      _connectionService.currentVehicleId = sel.connectionId;
      final parser = _secondaryParsers[sel.connectionId!];
      parser?.setAllowedDeviceIds(sel.systemId, sel.componentId);
      final context = MavlinkNetwork.instance.vehicleFor(
        connectionId: sel.connectionId,
        systemId: sel.systemId,
      );
      if (context != null) {
        _replaceHudTelemetryFromSnapshot(context.telemetry);
      } else {
        _replaceHudTelemetryFromSnapshot(
          TelemetryData()
            ..systemId = sel.systemId
            ..componentId = sel.componentId,
        );
      }
      unawaited(
        _requestDisplayVehicleDataStreams(
          sel.systemId,
          sel.componentId,
        ),
      );
    } else {
      _currentVehicleId = null;
      _connectionService.currentVehicleId = null;
      _mavlinkParser.adapterListener.setSystemTargetFromSelection(
        sel.systemId,
        sel.componentId,
      );
      _mavlinkParser.setAllowedDeviceIds(sel.systemId, sel.componentId);
      unawaited(
        _requestDisplayVehicleDataStreams(sel.systemId, sel.componentId),
      );
    }
    notifyListeners();
  }

  void _hydrateParameterViewFromVehicle(_ActiveDisplayVehicle selected) {
    _parameters.clear();
    _parameterTypes.clear();
    final context = MavlinkNetwork.instance.vehicleFor(
      connectionId: selected.connectionId,
      systemId: selected.systemId,
    );
    final values =
        context?.parameters.forComponent(selected.componentId) ?? const {};
    for (final entry in values.entries) {
      _parameters[entry.key] = entry.value.value;
      _parameterTypes[entry.key] = entry.value.type;
    }
    _parameterLoaded = _parameters.length;
  }

  bool _isActiveDisplayConnection(String connectionId) =>
      _activeDisplayVehicle?.connectionId == connectionId;

  Future<void> _restoreActiveDisplayVehicleIfSaved() async {
    final conn = _storageService.getDisplayVehicleConnectionId();
    final (sys, comp) = _storageService.getMissionTargetOverrides();
    if (sys <= 0) return;
    final componentId = comp > 0 ? comp : 1;
    debugPrint(
      '📡 [MissionTarget] 恢复保存的载具目标: systemId=$sys, componentId=$componentId, conn=${conn ?? 'main'}',
    );
    _activeDisplayVehicle = _ActiveDisplayVehicle(
      connectionId: conn,
      systemId: sys,
      componentId: componentId,
    );
    await _applyActiveDisplayVehicle();
  }

  /// 开源单机版不提供多载具切换选择器。
  bool get shouldShowVehicleSelector => false;

  /// 当前 HUD 显示的载具键：`main|sys|comp` 或 `connectionId|sys|comp`。
  String get activeDisplayVehicleKey {
    final sel = _activeDisplayVehicle;
    if (sel != null) {
      final conn = sel.connectionId ?? 'main';
      return '$conn|${sel.systemId}|${sel.componentId}';
    }
    final sys = _telemetryData.systemId;
    final comp = _telemetryData.componentId;
    if (sys > 0) return 'main|$sys|$comp';
    return 'main|0|0';
  }

  /// 供选择器 Selector 使用的摘要。
  String get vehicleSelectorDigest => activeDisplayVehicleKey;

  /// 载具下拉选项：(key, label)。
  List<(String key, String label)> get vehicleSelectorOptions => const [];

  /// 切换主界面绑定的飞机：遥测、地图、解锁状态、指令目标统一切换。
  Future<void> selectDisplayVehicleByKey(
    String key, {
    bool allowAutomaticParameterLoad = true,
  }) async {
    final parts = key.split('|');
    if (parts.length != 3) return;
    final connPart = parts[0];
    final sys = int.tryParse(parts[1]) ?? 0;
    final comp = int.tryParse(parts[2]) ?? 0;
    if (sys <= 0) return;
    final componentId = comp > 0 ? comp : 1;

    _activeDisplayVehicle = _ActiveDisplayVehicle(
      connectionId: connPart == 'main' ? null : connPart,
      systemId: sys,
      componentId: componentId,
    );
    await _applyActiveDisplayVehicle(
      allowAutomaticParameterLoad: allowAutomaticParameterLoad,
    );
    if (!allowAutomaticParameterLoad) return;
    // 切换到尚未拉过参的载具时自动补拉，避免「全部参数」只剩零星 STAT_*
    final sel = _activeDisplayVehicle;
    final cachedParamCount = sel == null
        ? 0
        : (MavlinkNetwork.instance
                  .vehicleFor(
                    connectionId: sel.connectionId,
                    systemId: sel.systemId,
                  )
                  ?.parameters
                  .forComponent(sel.componentId)
                  .length ??
              0);
    if (!_isLoadingParameters &&
        _parameters.length < _minPlausibleFullParamCount &&
        cachedParamCount < _minPlausibleFullParamCount &&
        !_isDtuCloudLink &&
        !_isMavlinkRemoteGuestLink) {
      requestParameterList(force: true);
    }
  }

  /// 主连接解析结果是否应写入主界面 [_telemetryData]。
  bool _shouldApplyMainParserHudUpdate(TelemetryData parsed) {
    final sel = _activeDisplayVehicle;
    if (sel?.connectionId != null) return false;
    if (sel != null) {
      return parsed.systemId == sel.systemId &&
          parsed.componentId == sel.componentId;
    }
    final (ovSys, ovComp) = missionTargetOverrideValues;
    if (ovSys > 0 && ovComp > 0) {
      return parsed.systemId == ovSys && parsed.componentId == ovComp;
    }
    return true;
  }

  void _replaceHudTelemetryFromSnapshot(TelemetryData source) {
    _telemetryData.copyFrom(source);
  }

  void _resetHudStateOnVehicleSwitch() {
    _armedDebounceValue = null;
    _armedDebounceTime = null;
    _lastHeartbeatReceivedTime = null;
    _lastTelemetrySyncTime = null;
    _hasSkippedTelemetrySync = false;
    _pendingUiUpdateTimer?.cancel();
    _pendingUiUpdateTimer = null;
    _hasPendingUpdate = false;
  }

  Future<void> _requestDisplayVehicleDataStreams(
    int targetSystem,
    int targetComponent,
  ) async {
    if (!_connectionService.isConnected) return;
    const streamHz = 10;
    for (final streamId in [0, 2, 6]) {
      await MavlinkCommandBuilder.requestDataStream(
        _connectionService,
        targetSystem,
        targetComponent,
        streamId,
        streamHz,
        1,
      );
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
  }

  /// 当前是否使用了手动覆盖（用于 UI 显示）
  bool get hasMissionTargetOverride {
    final (s, c) = _storageService.getMissionTargetOverrides();
    return s > 0 || c > 0;
  }

  /// 当前手动覆盖的 (systemId, componentId)，无覆盖时为 (0, 0)。供「当前飞机」等 UI 显示与下拉取值。
  (int systemId, int componentId) get missionTargetOverrideValues =>
      _storageService.getMissionTargetOverrides();

  /// 阶段三：已见设备列表（仅 HEARTBEAT 登记），供设备下拉等 UI 使用
  List<(int sysid, int compid)> get knownDeviceIds =>
      _mavlinkParser.adapterListener.knownDeviceIds;

  /// 当前连接会话内由 AUTOPILOT1 HEARTBEAT 确认的飞控 SYS ID。
  Set<int> get knownAutopilotSystemIds => knownDeviceIds
      .where((device) => device.$1 > 0 && device.$2 == 1)
      .map((device) => device.$1)
      .toSet();

  bool get hasMultipleAutopilotTargets => knownAutopilotSystemIds.length >= 2;

  /// 从飞控下载的航点任务（主界面地图显示用）
  Mission? get missionFromFc => _missionFromFc;

  /// 飞控 MISSION 下载完成：与本地 storage / 当前缓存 metadata 合并后再发布。
  Future<void> _applyMergedMissionDownload(Mission downloaded) async {
    try {
      final storage = StorageService();
      if (!storage.isInitialized) {
        await storage.init();
      }
      final localMission = storage.loadCurrentMission();
      final previousMetadata =
          localMission?.metadata ??
          _missionFromFc?.metadata ??
          downloaded.metadata;
      final t = telemetryData;
      final vehicleType = VehicleTypeDetector.detectVehicleType(
        parameters,
        t.mavType,
        firmwareVersion: t.firmwareVersion,
        firmwareName: t.firmwareName,
      );
      final merged = MissionSync.mergeDownloaded(
        downloaded,
        previousMetadata: previousMetadata,
        vehicleType: vehicleType,
      );
      setMissionFromFc(merged);
      if (merged.items.isNotEmpty) {
        await storage.saveCurrentMission(merged);
      }
    } catch (e) {
      debugPrint('⚠️ [Mission] 下载合并失败，使用原始任务: $e');
      setMissionFromFc(downloaded);
    }
  }

  /// 设置飞控任务（用于任务规划嵌入版下载后同步）
  ///
  /// [notify] 为 false 时仅更新内存引用（任务规划面板已打开时拖航点写盘用，
  /// 避免每次松手触发全Apply [notifyListeners] 与 prefs 写叠加卡顿）。
  void setMissionFromFc(Mission? mission, {bool notify = true}) {
    if (_missionFromFc != mission) {
      _missionFromFc = mission;
      if (notify) {
        notifyListeners();
      }
    }
  }

  /// 任务规划 HOME 点（主界面优先用此显示 RTL/地图 HOME，与任务规划右上角一致）
  (double? lat, double? lon, double? alt) get missionPlanningHome => (
    _missionPlanningHomeLat,
    _missionPlanningHomeLon,
    _missionPlanningHomeAlt,
  );

  /// 最近一次 **HOME_POSITION** 遥测（与任务规划是否接管 [MavlinkAdapterListener.onHomePositionCallback] 无关）
  ({double lat, double lon, double alt})? get lastTelemetryHomePosition {
    final lat = _lastHomePositionLat;
    final lon = _lastHomePositionLon;
    if (lat == null || lon == null) return null;
    if (lat == 0.0 && lon == 0.0) return null;
    return (lat: lat, lon: lon, alt: _lastHomePositionAlt ?? 0.0);
  }

  /// 设置任务规划 HOME 点（由任务规划在下载/编辑/拖动/设为我的位置/加载文件后调用）
  void setMissionPlanningHome(double? lat, double? lon, double? alt) {
    if (_missionPlanningHomeLat != lat ||
        _missionPlanningHomeLon != lon ||
        _missionPlanningHomeAlt != alt) {
      _missionPlanningHomeLat = lat;
      _missionPlanningHomeLon = lon;
      _missionPlanningHomeAlt = alt;
      notifyListeners();
    }
  }

  /// 重新连接任务服务并下载航点（任务规划关闭后恢复主界面使用）
  void reconnectMissionServiceAndDownload() {
    connectMissionService();
    downloadMissionFromFc();
  }

  /// 连接任务服务到 MAVLink 适配器。
  /// 使用 missionTarget* 作为目标，避免用 _telemetryData 的 1/1 覆盖用户手动设置的 57/1（MLRS）。
  void connectMissionService() {
    final sysId = missionTargetSystemId;
    final compId = missionTargetComponentId;
    _missionService.setTarget(
      sysId,
      compId,
      connectionId: missionTargetConnectionId,
    );
    _missionService.connectToAdapterListener(_mavlinkParser.adapterListener);
    _missionService.terrainProtocolService = _terrainProtocolService;
  }

  /// 规划页开始上传前打断后台自动下载，避免 MISSION 协议互抢。
  void abortBackgroundMissionDownload() {
    _deferMissionDownloadRequest = false;
    _missionService.cancelDownload();
  }

  /// 连接 MAVLink 地形协议服务到适配器。
  void connectTerrainProtocolService() {
    _terrainProtocolService.isTerrainEnabled = () {
      final ap = telemetryData.autopilotType;
      if (ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
        // PX4 无 TERRAIN_ENABLE 参数，默认允许响应地形请求（若固件启用 EKF2 地形融合或 GF_*）
        return true;
      }
      return (_parameters['TERRAIN_ENABLE'] ?? 0) >= 1;
    };
    _terrainProtocolService.getTerrainSpacing = () =>
        (_parameters['TERRAIN_SPACING'] ?? 100).round();
    _terrainProtocolService.getParameters = () =>
        Map<String, double>.from(_parameters);
    _terrainProtocolService.connectToAdapterListener(
      _mavlinkParser.adapterListener,
    );
  }

  /// 从飞控下载航点任务（仅 MAVLink 协议）
  void downloadMissionFromFc() {
    if (currentProtocol != ProtocolType.mavlink &&
        currentProtocol != ProtocolType.mavlink2)
      return;
    if (!_connectionService.isConnected) return;
    if (MissionProtocolGuard.isActive) {
      debugPrint('⏸️ [TelemetryProvider] 任务上传中，跳过自动航点下载');
      return;
    }
    if (_isLoadingParameters) {
      _deferMissionDownloadRequest = true;
      debugPrint('⏸️ [参数优先] 参数加载中：延后 MISSION 下载请求');
      return;
    }
    if (FlightLogTransferGuard.isActive) {
      debugPrint(
        'ℹ️ [TelemetryProvider] 飞控 DataFlash 日志下载进行中，跳过航点任务下载（避免 LOG_DATA 占满链路导致误报超时）',
      );
      return;
    }
    _missionService.downloadMission();
  }

  bool get _isMavlinkOrUnknownProtocol {
    return currentProtocol == ProtocolType.mavlink ||
        currentProtocol == ProtocolType.mavlink2 ||
        currentProtocol == ProtocolType.unknown;
  }

  void _requestAutopilotVersion({bool allowDefer = true}) {
    if (!_connectionService.isConnected) return;
    if (!_isMavlinkOrUnknownProtocol) return;
    if (_isLoadingParameters) {
      if (allowDefer) {
        _deferAutopilotVersionRequest = true;
        debugPrint('⏸️ [参数优先] 参数加载中：延后 AUTOPILOT_VERSION 请求');
      }
      return;
    }
    final fc = resolveMavlinkAutopilotCommandTarget();
    MavlinkCommandBuilder.sendRequestAutopilotVersion(
      _connectionService,
      fc.$1,
      fc.$2,
    );
  }

  void _requestVideoStreamInformation() {
    if (!_connectionService.isConnected) return;
    if (!_isMavlinkOrUnknownProtocol) return;
    if (_videoStreamInfoRequested) return;
    final storage = StorageService();
    if (!storage.getMavlinkAutostreamEnabled()) return;
    final sourceType = storage.getString('video_source_type') ?? 'rtsp';
    if (sourceType == 'openipc') return;

    _videoStreamInfoRequested = true;
    final fc = resolveMavlinkAutopilotCommandTarget();
    MavlinkCommandBuilder.sendRequestVideoStreamInformation(
      _connectionService,
      fc.$1,
      fc.$2,
    );
  }

  void _drainDeferredLinkRequestsAfterParamLoad() {
    if (!_connectionService.isConnected || _isLoadingParameters) return;
    if (_deferAutopilotVersionRequest) {
      _deferAutopilotVersionRequest = false;
      debugPrint('▶️ [参数优先] 参数加载完成：补发 AUTOPILOT_VERSION 请求');
      _requestAutopilotVersion(allowDefer: false);
    }
    if (_deferMissionDownloadRequest) {
      _deferMissionDownloadRequest = false;
      debugPrint('▶️ [参数优先] 参数加载完成：补发 MISSION 下载请求');
      downloadMissionFromFc();
    }
    if (!_videoStreamInfoRequested &&
        _storageService.getMavlinkAutostreamEnabled() &&
        (_storageService.getString('video_source_type') ?? 'rtsp') !=
            'openipc') {
      debugPrint('▶️ [参数优先] 参数加载完成：补发 VIDEO_STREAM_INFORMATION 请求');
      _requestVideoStreamInformation();
    }
    _drainDeferredParamReadRequestsAfterParamLoad();
  }

  void _drainDeferredParamReadRequestsAfterParamLoad() {
    if (!_connectionService.isConnected || _isLoadingParameters) return;
    if (_deferredParamReadNames.isEmpty) return;
    // 仅补发仍未落库的参数，避免全量完成后继续制造大量 by-name 回包。
    final names = _deferredParamReadNames
        .where((n) => !_parameters.containsKey(n))
        .toList(growable: false);
    _deferredParamReadNames.clear();
    if (names.isEmpty) return;
    debugPrint('▶️ [参数优先] 参数加载完成：补发 ${names.length} 个延后按名请求');
    requestParametersByNames(names);
  }

  void _logParamDownloadProgressRate() {
    if (!_isLoadingParameters || _paramDownloadStartAt == null) return;
    final now = DateTime.now();
    final shouldLog =
        _paramLastRateLogAt == null ||
        now.difference(_paramLastRateLogAt!) >= const Duration(seconds: 2);
    if (!shouldLog) return;
    final elapsedMs = now
        .difference(_paramDownloadStartAt!)
        .inMilliseconds
        .clamp(1, 1 << 30);
    final totalRate = (_parameters.length * 1000.0) / elapsedMs;
    final deltaCount = _parameters.length - _paramRateSnapshotCount;
    final windowMs = _paramLastRateLogAt == null
        ? elapsedMs
        : now.difference(_paramLastRateLogAt!).inMilliseconds.clamp(1, 1 << 30);
    final windowRate = (deltaCount * 1000.0) / windowMs;
    _paramRateSnapshotCount = _parameters.length;
    _paramLastRateLogAt = now;
    debugPrint(
      '📈 [参数吞吐] 已存储=${_parameters.length} total=${totalRate.toStringAsFixed(1)}个/秒 window=${windowRate.toStringAsFixed(1)}个/秒',
    );

    // 参数下载中后段若窗口吞吐持续过低，给出低频提示，便于定位是否被 UI/日志/业务回调拖慢。
    final shouldWarnSlowWindow =
        _isUsbConnection &&
        _parameters.length >= 800 &&
        windowRate < 6.0 &&
        elapsedMs > 12000;
    if (shouldWarnSlowWindow &&
        (_paramSlowWindowWarnAt == null ||
            now.difference(_paramSlowWindowWarnAt!) >=
                const Duration(seconds: 12))) {
      _paramSlowWindowWarnAt = now;
      debugPrint(
        '⚠️ [参数吞吐] 窗口速率偏低(${windowRate.toStringAsFixed(1)}个/秒)，可能存在参数页重建/日志开销抢占',
      );
    }
  }

  /// 当前参数同步阶段（供 UI 区分「下载参数文件」与「逐条接收参数」）。
  ParamSyncStage get paramSyncStage => _paramSyncStage;

  /// 快速路径失败并已回退逐条拉参的原因；成功或未回退时为 null。
  String? get paramPckFallbackReason => _paramPckFallbackReason;

  /// MAVFTP 下载百分比 0–100；不在 FTP 阶段时为 null。
  int? get ftpParamDownloadPercent =>
      _paramSyncStage == ParamSyncStage.ftpDownload
          ? (_ftpParamDownloadPercent < 0 ? 0 : _ftpParamDownloadPercent)
          : null;

  /// 整包正在第几次重试（附带读块）；首次尝试或已结束时为 null。
  String? get ftpRetryNote =>
      _paramSyncStage == ParamSyncStage.ftpDownload ? _ftpRetryNote : null;

  /// 获取参数加载进度（0.0-1.0）
  /// 参考：AGC/android工程 MainActivity.java 第3837-3847行
  double get parameterLoadProgress {
    // CRSF协议不支持参数请求，不显示进度条
    if (isCrsfProtocol) {
      return 0.0;
    }

    // param.pck 快速路径：文件下载期间没有任何 PARAM_VALUE，按已收参数数
    // 算出来的 1% 是假进度。改用 MAVFTP 的真实下载百分比，界面才会连续前进。
    if (shouldUseFtpParamProgress(_paramSyncStage, _isLoadingParameters)) {
      return mapFtpProgressToParamProgress(_ftpParamDownloadPercent);
    }

    // 如果正在加载参数，但没有收到任何参数，返回0
    if (_isLoadingParameters && _parameterLoaded == 0 && _parameters.isEmpty) {
      return 0.0;
    }

    // 总数仅信任飞控 PARAM_VALUE.param_count；勿用已收个数当分母（仅 1 条时会误显示 100%）
    final effectiveCount = (_parameterCount > 0 && _parameterCount <= 5000)
        ? _parameterCount
        : null;

    if (effectiveCount != null && effectiveCount > 0) {
      final byIndex = _receivedParamIndices.length;
      final actualLoaded = byIndex > _parameters.length
          ? (byIndex > _parameterLoaded ? byIndex : _parameterLoaded)
          : (_parameters.length > _parameterLoaded
                ? _parameters.length
                : _parameterLoaded);
      final progress = (actualLoaded / effectiveCount).clamp(0.0, 1.0);
      // debugPrint('📊 [进度计算] actualLoaded=$actualLoaded, effectiveCount=$effectiveCount, progress=${(progress * 100).toStringAsFixed(1)}%');
      return progress;
    } else if (_parameterLoaded > 0 || _parameters.isNotEmpty) {
      // 未知总数：基于已接收数量估算（假设最多1000个参数）
      // 最多显示99%，直到知道总数
      final actualLoaded = _parameters.length > _parameterLoaded
          ? _parameters.length
          : _parameterLoaded;
      final progress = (actualLoaded / 1000.0).clamp(0.0, 0.99);
      // debugPrint('📊 [进度计算] 未知总数，actualLoaded=$actualLoaded, 估算进度=${(progress * 100).toStringAsFixed(1)}%');
      return progress;
    }
    return 0.0;
  }

  /// 参数同步 UI：已接收数量（index 集合与存储数较大值，与 1231/1243 一致）。
  int get parameterSyncLoadedCount {
    final byIndex = _receivedParamIndices.length;
    final byStore = _parameters.length > _parameterLoaded
        ? _parameters.length
        : _parameterLoaded;
    return byIndex > byStore ? byIndex : byStore;
  }

  /// 参数同步 UI：已知总数；未知时为 null。
  int? get parameterSyncTotalCount =>
      (_parameterCount > 0 && _parameterCount <= 5000) ? _parameterCount : null;

  /// 获取参数列表（从遥测数据中获取）
  /// 参考：AGC/android工程 MainActivity.java 参数存储
  Map<String, double> get parameters {
    return Map.unmodifiable(_parameters);
  }

  /// 获取参数类型
  int? getParameterType(String paramName) {
    return _parameterTypes[paramName];
  }

  /// 更新参数值（用于导入参数时更新本地缓存）
  ///
  /// 第四参 [notify] 为 false 时仅写入缓存，供批量导入时节流 UI 刷新。
  void updateParameter(
    String paramName,
    double paramValue, [
    int? paramType,
    bool notify = true,
  ]) {
    _parameters[paramName] = paramValue;
    if (paramType != null) {
      _parameterTypes[paramName] = paramType;
    }
    _noteFcScreenParamReceived(paramName);
    if (notify) {
      notifyListeners();
    }
  }

  /// 批量导入等场景下手动刷新参数 UI（与 [updateParameter] 的 notify:false 配合）。
  void notifyParameterListeners() {
    notifyListeners();
  }

  /// 离开「飞控设置」时收掉「按页拉参中」的 UI 状态。
  ///
  /// 已收到的参数不受影响，只是不再让设备页顶着"正在加载参数"。
  /// 飞控不会回包的参数名（固件没实现/拼写不一致）尤其需要这个兜底。
  void dismissFcScreenParamLoad() {
    var dirty = false;

    // 1) 按页拉参残留：有些参数名飞控不会回包，队列永远清不空
    if (_pendingFcScreenParamNames.isNotEmpty) {
      debugPrint(
        '🧹 [参数子页] 离开设置页，结束按页拉参 UI 状态'
        '（剩余 ${_pendingFcScreenParamNames.length} 个未回包）',
      );
      _clearFcScreenParamLoadState();
      dirty = true;
    }

    // 2) 状态不一致：参数表已空但计数/加载标记还留着 → 界面上就是
    //    「正在加载参数 0% (1024/1024)」加底部「参数: --」这种自相矛盾的画面。
    //    返回设备页时统一清成「未加载」。
    if (_parameters.isEmpty && _parameterCount > 0) {
      debugPrint('🧹 [参数列表] 清掉残留计数 '
          '(count=$_parameterCount loaded=$_parameterLoaded loading=$_isLoadingParameters)');
      _parameterCount = 0;
      _parameterLoaded = 0;
      _receivedParamIndices.clear();
      _isLoadingParameters = false;
      _paramBackgroundGapFill = false;
      _paramSyncStage = ParamSyncStage.idle;
      _ftpParamDownloadPercent = -1;
      _paramPckFallbackReason = null;
      _paramLoadTimeoutTimer?.cancel();
      _paramLoadTimeoutTimer = null;
      dirty = true;
    }

    if (dirty) notifyListeners();
  }

  void _clearFcScreenParamLoadState() {
    _fcScreenParamLoadTimeoutTimer?.cancel();
    _fcScreenParamLoadTimeoutTimer = null;
    _pendingFcScreenParamNames.clear();
    _fcScreenParamLoadTotal = 0;
  }

  void _trackFcScreenParamLoadStart(Iterable<String> names) {
    // 子页按名拉参进度：4G 数传与 BLE 均启用；USB 等仍可按名补参但不阻塞 UI。
    if (!_usesFcScreenManifestParams) return;
    final before = _pendingFcScreenParamNames.length;
    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      _pendingFcScreenParamNames.add(name.toUpperCase());
    }
    if (_pendingFcScreenParamNames.length <= before) return;
    _fcScreenParamLoadTotal = _pendingFcScreenParamNames.length;
    // 只在「本轮第一次入队」时启动计时器，后续子页继续入队不再重新计时：
    // 否则用户每点一个子页就把 8 秒往后推，永远等不到超时清理。
    _fcScreenParamLoadTimeoutTimer ??= Timer(_fcScreenParamLoadTimeout, () {
      if (_pendingFcScreenParamNames.isEmpty) return;
      debugPrint(
        '⚠️ [参数子页] 按名拉参超时，剩余 ${_pendingFcScreenParamNames.length} 个未回包',
      );
      _clearFcScreenParamLoadState();
      notifyListeners();
    });
    notifyListeners();
  }

  void _noteFcScreenParamReceived(String paramId) {
    if (_pendingFcScreenParamNames.isEmpty) return;
    final key = paramId.trim().toUpperCase();
    if (!_pendingFcScreenParamNames.remove(key)) return;
    // 收到了就清掉重试计数，后续若该值被失效可重新请求。
    _fcScreenParamAttempts.remove(key);
    if (_pendingFcScreenParamNames.isEmpty) {
      _fcScreenParamLoadTimeoutTimer?.cancel();
      _fcScreenParamLoadTimeoutTimer = null;
      _fcScreenParamLoadTotal = 0;
    }
    // 拉参期间逐条通知会与参数进度通知叠加，合并到同一个节流窗口。
    if (_isLoadingParameters) {
      _throttleParamLoadNotifyListeners();
    } else {
      notifyListeners();
    }
  }

  /// 从本地缓存移除指定参数名（供按名刷新 UI：全量已加载时键仍存在会导致等待逻辑误判）。
  void invalidateParametersByNames(Iterable<String> paramNames) {
    // 全量拉参期间禁止删缓存：否则会出现“index进度很高，但已存储数量被反复删低”的假卡住。
    if (_isLoadingParameters) {
      int deferred = 0;
      for (final raw in paramNames) {
        final name = raw.trim();
        if (name.isEmpty) continue;
        if (_deferredParamReadNames.add(name)) deferred++;
      }
      if (deferred > 0 && kDebugMode) {
        debugPrint('⏸️ [参数失效] 全量加载中，延后 $deferred 个参数失效请求（不删除本地缓存）');
      }
      return;
    }
    bool changed = false;
    for (final n in paramNames) {
      if (n.isEmpty) continue;
      if (_parameters.remove(n) != null) changed = true;
      if (_parameterTypes.remove(n) != null) changed = true;
    }
    if (changed) notifyListeners();
  }

  /// 检测是否是华为设备（缓存结果，避免重复检测）
  Future<bool> _isHuaweiDevice() async {
    if (_isHuaweiDeviceCache != null) {
      return _isHuaweiDeviceCache!;
    }

    try {
      if (Platform.isAndroid) {
        final androidInfo = await _deviceInfo.androidInfo;
        final manufacturer = androidInfo.manufacturer.toLowerCase();
        _isHuaweiDeviceCache =
            manufacturer.contains('huawei') || manufacturer.contains('honor');
        if (_isHuaweiDeviceCache == true) {
          debugPrint(
            '📱 [设备检测] 检测到华为设备: ${androidInfo.manufacturer} ${androidInfo.model}',
          );
        }
        return _isHuaweiDeviceCache!;
      }
    } catch (e) {
      debugPrint('⚠️ [设备检测] 检测设备信息失败: $e');
    }

    _isHuaweiDeviceCache = false;
    return false;
  }

  /// 请求参数列表（公开方法）。
  /// [force] 为 true 时忽略「正在加载」与防抖。
  /// 多飞控与 4G 数传均禁止自动全量拉参；仅「全部参数」页显式传入
  /// [manualRefresh] 时允许，并定向当前选中的飞控。
  void requestParameterList({bool force = false, bool manualRefresh = false}) {
    // CRSF协议不支持参数请求
    if (isCrsfProtocol) {
      debugPrint('⚠️ [参数列表] CRSF协议不支持参数请求');
      return;
    }
    if (hasMultipleAutopilotTargets && !manualRefresh) {
      debugPrint('⏸️ [参数列表] 已识别多个飞控 SYS ID，不自动全量拉参；请在「全部参数」页手动加载');
      _skipAutomaticFullParameterLoadForMultipleTargets();
      return;
    }
    if (_isDtuCloudLink && !manualRefresh) {
      debugPrint('⏸️ [4G数传] 不自动全量拉参，请在「全部参数」页手动点击「刷新参数」');
      return;
    }
    // 关键修复：某些流程会临时禁用参数回调（clearParametersAndStopRefresh），
    // 若后续发生飞控重启/重连但未显式恢复，会导致收到PARAM_VALUE却无法存储，
    // 出现“[参数存储] onParameterValueReceived回调未设置”并使UI显示异常。
    _ensureParameterCallbacksEnabled();
    _requestParameterList(force: force);
  }

  void _skipAutomaticFullParameterLoadForMultipleTargets() {
    _pendingParamRequest = null;
    _heartbeatWaitTimer?.cancel();
    _heartbeatWaitTimer = null;
    _heartbeatParamWaitArmed = false;

    // 连接阶段原计划优先拉参时，任务、版本和视频请求会被延后。现在既然
    // 明确跳过自动拉参，就恢复这些正常链路请求，不能让它们永久挂起。
    if (_connectionService.isConnected &&
        !_isLoadingParameters &&
        _deferMissionDownloadRequest) {
      _deferAutopilotVersionRequest = true;
      _drainDeferredLinkRequestsAfterParamLoad();
    }
  }

  /// 用户断开 / 切换连接前：作废进行中的拉参会话，避免 MAVFTP 与 UI 定时器拖死主线程。
  void _abortParameterLoadForDisconnect() {
    _paramLoadSessionId++;
    _paramLoadUpdateTimer?.cancel();
    _paramLoadUpdateTimer = null;
    _hasPendingParamLoadUpdate = false;
    _lastParamLoadUpdateTime = null;
    if (_isLoadingParameters) {
      debugPrint('⏹️ [参数列表] 连接断开，中止拉参会话');
      _forceResetParameterLoadStateOnly();
    }
  }

  Future<void> _beforeDisconnectHook() async {
    _abortParameterLoadForDisconnect();
    await _deactivateHighLatencyIfNeeded();
  }

  /// 仅清除「参数加载中」相关定时器与标志；[_requestParameterList] 随后会清空并重拉 [parameters]。
  void _forceResetParameterLoadStateOnly() {
    _paramLoadSessionId++;
    _isLoadingParameters = false;
    _paramBackgroundGapFill = false;
    _paramLoadLockedSystemId = 0;
    _paramLoadLockedComponentId = 0;
    _lastParamProgressTime = null;
    _lastParamStallRetryTime = null;
    _paramStallRetryCount = 0;
    _paramDownloadStartAt = null;
    _paramFirstValueAt = null;
    _paramLastRateLogAt = null;
    _paramRateSnapshotCount = 0;
    _lastParamProgressTime = null;
    _lastParamStallRetryTime = null;
    _paramStallRetryCount = 0;
    _paramSlowWindowWarnAt = null;
    _lastByNameParamResponseLogAt = null;
    _paramLoadTimeoutTimer?.cancel();
    _paramLoadTimeoutTimer = null;
    _bleGapFillTimer?.cancel();
    _bleGapFillTimer = null;
    _bleGapFillMissingIndices = [];
    _bleGapFillNextIndex = 0;
    _bleGapFillRequestCount = 0;
    _deferredParamReadNames.clear();
  }

  /// MAVLink `PARAM_REQUEST_*` 的目标：优先指向已识别的 AUTOPILOT1。
  /// 参数表仅在飞控 component 1；勿把中继/外设心跳的 component（如 255/6）当作目标，
  /// 否则 Win/USB 首次拉参只收到零星按名回包（如 STAT_RUNTIME），手动刷新才正常。
  (int systemId, int componentId) _mavlinkParamCommandTarget() {
    const int mavCompIdAutopilot1 = 1;
    // 全量拉参进行中：锁定目标，避免多机心跳把过滤条件改飞。
    if (_isLoadingParameters &&
        _paramLoadLockedSystemId > 0 &&
        _paramLoadLockedComponentId > 0) {
      return (_paramLoadLockedSystemId, _paramLoadLockedComponentId);
    }
    final selected = _activeDisplayVehicle;
    if (selected != null && selected.systemId > 0) {
      return (selected.systemId, mavCompIdAutopilot1);
    }
    if (_autopilotParamListSystemId > 0) {
      return (_autopilotParamListSystemId, mavCompIdAutopilot1);
    }
    // 解析器侧目标；主界面 _telemetryData 可能为 0。
    final parserTd = _mavlinkParser.telemetryData;
    if (parserTd.systemId > 0 && parserTd.componentId == mavCompIdAutopilot1) {
      return (parserTd.systemId, mavCompIdAutopilot1);
    }
    if (_hasReceivedHeartbeat &&
        _telemetryData.componentId == mavCompIdAutopilot1 &&
        _telemetryData.systemId > 0) {
      return (_telemetryData.systemId, mavCompIdAutopilot1);
    }
    // USB/串口直连（含 Windows）：在见到 AUTOPILOT1 心跳前默认 sys/1，优于广播 0/0
    // 或被「最后一条心跳」的中继 component 污染。
    if (_isUsbConnection && _telemetryData.systemId > 0) {
      return (_telemetryData.systemId, mavCompIdAutopilot1);
    }
    if (_isUsbConnection && parserTd.systemId > 0) {
      return (parserTd.systemId, mavCompIdAutopilot1);
    }
    final sys = (_hasReceivedHeartbeat && _telemetryData.systemId > 0)
        ? _telemetryData.systemId
        : (parserTd.systemId > 0 ? parserTd.systemId : 0);
    if (sys <= 0) {
      return (0, 0);
    }
    return (sys, mavCompIdAutopilot1);
  }

  /// 不依赖主界面 HUD 门控：从 AUTOPILOT1 心跳学习拉参目标并推进待执行拉参。
  /// HUD 被挡住时若只在 onDataUpdated 里置位会导致永远等不到 HEARTBEAT。
  void _noteAutopilotHeartbeatSeen(int systemId, int componentId) {
    if (systemId <= 0 || componentId <= 0) return;
    const int mavCompIdAutopilot1 = 1;

    final wasFirst = !_hasReceivedHeartbeat;
    if (wasFirst) {
      _hasReceivedHeartbeat = true;
      debugPrint(
        '✅ [HEARTBEAT检测] 已收到有效HEARTBEAT: systemId=$systemId, componentId=$componentId（独立于HUD）',
      );
    }

    if (componentId == mavCompIdAutopilot1) {
      final selected = _activeDisplayVehicle;
      if (selected != null) {
        if (selected.systemId == systemId) {
          _autopilotParamListSystemId = systemId;
          _autopilotParamListComponentId = mavCompIdAutopilot1;
        }
      } else if (_heartbeatWindowTimer == null &&
          _autopilotParamListSystemId <= 0) {
        // 选主窗口结束后、且尚无目标时再粘住飞控，避免窗口内首条杂散心跳定错 SYSID
        _autopilotParamListSystemId = systemId;
        _autopilotParamListComponentId = mavCompIdAutopilot1;
      }
    }

    // 不限 wasFirst：恢复保存的 SYS 目标会先把 _hasReceivedHeartbeat 置 true，
    // 若只在首次心跳冲刷，待执行拉参会永远卡住（表现为要进「全部参数」手动刷新）。
    if (_pendingParamRequest != null &&
        (_heartbeatWindowTimer == null || _activeDisplayVehicle != null)) {
      _flushPendingParamRequest(reason: 'heartbeat_seen_sys=$systemId');
    }
  }

  /// 冲刷连接后等待中的自动拉参回调。
  void _flushPendingParamRequest({required String reason}) {
    final request = _pendingParamRequest;
    if (request == null) return;
    _pendingParamRequest = null;
    _heartbeatWaitTimer?.cancel();
    _heartbeatWaitTimer = null;
    _heartbeatParamWaitArmed = false;
    final delay = _isUsbConnection
        ? const Duration(milliseconds: 80)
        : const Duration(milliseconds: 300);
    debugPrint(
      '📋 [参数请求] 冲刷待执行拉参 reason=$reason delay=${delay.inMilliseconds}ms',
    );
    Future.delayed(delay, () {
      if (_connectionService.isConnected) {
        request();
      }
    });
  }

  /// 连接已就绪且参数明显不完整时，主动发起全量拉参（避免只靠手动刷新）。
  void _ensureFullParameterListIfSparse({required String reason}) {
    if (!_connectionService.isConnected) return;
    // BLE：参数按需拉（进「飞控设置」的某个子页才请求那一页的几十个）。
    // 这里如果兜底全量，用户一进设备页就会看到 12KB 的整包下载，
    // 与「进设备页不拉参数」的设计冲突。
    if (_connectionService.currentType == ConnectionType.bluetooth) return;
    if (_isDtuCloudLink || _isMavlinkRemoteGuestLink) return;
    if (_suppressAutoParamRequest) return;
    if (_isLoadingParameters) return;
    if (_parameters.length >= _minPlausibleFullParamCount) return;
    final (sys, comp) = _mavlinkParamCommandTarget();
    if (sys <= 0 || comp <= 0) return;
    debugPrint(
      '📋 [参数请求] 参数偏少(${_parameters.length})，自动全量拉参 reason=$reason target=$sys/$comp',
    );
    requestParameterList(force: true);
  }

  void _onPrimaryHeartbeatSeen(int systemId, int componentId) {
    _noteAutopilotHeartbeatSeen(systemId, componentId);
  }

  void _bindPrimaryHeartbeatSeenHandler() {
    _mavlinkParser.adapterListener.onHeartbeatSeen = _onPrimaryHeartbeatSeen;
  }

  /// 返回已学习的明确飞控目标；未知时返回 0/0，调用方不得退化为 SYS 1。
  (int systemId, int componentId) resolveMavlinkAutopilotCommandTarget() {
    return _mavlinkParamCommandTarget();
  }

  void _resetHighLatencyAutoActivateState() {
    _hlActivateSent = false;
    _mavlinkParser.resetLinkDetectionState();
  }

  void _startHighLatencyOnlyDetection() {
    if (isCrsfProtocol) return;
    _hlOnlyDetectionTimer?.cancel();
    _hlOnlyDetectionTimer = Timer(_hlOnlyGracePeriod, () {
      if (!_connectionService.isConnected) return;
      if (_mavlinkParser.receivedStandardHeartbeat) return;
      _maybeActivateHighLatencyLink(reason: 'no_heartbeat_grace');
    });
  }

  void _stopHighLatencyOnlyDetection() {
    _hlOnlyDetectionTimer?.cancel();
    _hlOnlyDetectionTimer = null;
  }

  Future<void> _maybeActivateHighLatencyLink({
    required String reason,
    int? systemId,
    int? componentId,
  }) async {
    if (!_connectionService.isConnected) return;
    if (_mavlinkParser.receivedStandardHeartbeat) return;
    if (_hlActivateSent) return;
    if (isCrsfProtocol) return;
    // MSP 链路（INAV/Betaflight）不发任何 MAVLink 命令：INAV 的 MSP 串口收到
    // 游离的 '#'(0x23) 会进 CLI、收到 'R'(0x52) 会重启进 bootloader，
    // MAVLink 帧里的二进制字节一旦命中，整条 MSP 会话就失效了。
    if (currentProtocol == ProtocolType.msp) return;

    final (fallbackSys, fallbackComp) = resolveMavlinkAutopilotCommandTarget();
    final sys = (systemId != null && systemId > 0) ? systemId : fallbackSys;
    final comp = (componentId != null && componentId > 0)
        ? componentId
        : fallbackComp;

    final ok = await MavlinkCommandBuilder.sendControlHighLatency(
      _connectionService,
      sys,
      comp,
      enable: true,
    );
    if (ok) {
      _hlActivateSent = true;
      debugPrint(
        '📡 [HL] 已自动激活 High Latency 遥测 (reason=$reason, target=$sys/$comp)',
      );
    }
  }

  Future<void> _deactivateHighLatencyIfNeeded() async {
    if (!_hlActivateSent) return;
    final (sys, comp) = resolveMavlinkAutopilotCommandTarget();
    await MavlinkCommandBuilder.sendControlHighLatency(
      _connectionService,
      sys,
      comp,
      enable: false,
    );
    _hlActivateSent = false;
  }

  /// 按参数名请求指定参数（用于 PID 等界面仅刷新当前用到的参数，不拉全量）
  /// 发送 PARAM_REQUEST_READ(param_index=-1)，飞控回 PARAM_VALUE，由现有回调写入 _parameters
  /// 按名拉参（PARAM_REQUEST_READ）的发送节奏。
  ///
  /// BLE / 经典蓝牙上行带宽很小，25ms 连发会在十几秒内灌满写入队列，
  /// 回包被大量丢弃（表现为「刷新后参数不全」），因此按链路分批 + 放慢；
  /// USB/TCP 等宽链路保持原来的密集发送，不牺牲刷新速度。
  ({int staggerMs, int batchSize, int batchPauseMs}) get fcParamByNamePacing {
    if (_isBleConnection) {
      return (staggerMs: 90, batchSize: 8, batchPauseMs: 300);
    }
    if (_isClassicBtTelemetryLink) {
      return (staggerMs: 70, batchSize: 10, batchPauseMs: 250);
    }
    if (_isDtuCloudLink) {
      return (staggerMs: 60, batchSize: 12, batchPauseMs: 200);
    }
    return (staggerMs: 25, batchSize: 30, batchPauseMs: 150);
  }

  /// 按当前链路节奏估算 [count] 个按名请求全部发完所需时间（不含回包等待）。
  int estimateByNameRequestMs(int count) {
    if (count <= 0) return 0;
    final pacing = fcParamByNamePacing;
    final batches = (count + pacing.batchSize - 1) ~/ pacing.batchSize;
    return count * pacing.staggerMs + (batches - 1) * pacing.batchPauseMs;
  }

  void requestParametersByNames(List<String> paramNames) {
    if (paramNames.isEmpty) return;
    if (isCrsfProtocol) {
      debugPrint('⚠️ [参数按名请求] 当前协议不支持');
      return;
    }
    if (!_connectionService.isConnected) return;
    _ensureParameterCallbacksEnabled();
    // 与 Mission Planner 行为对齐：全量拉参阶段不插入大量按名请求，避免 PARAM_REQUEST_LIST 被“抢带宽”。
    if (_isLoadingParameters) {
      int enqueued = 0;
      for (final raw in paramNames) {
        final name = raw.trim();
        if (name.isEmpty) continue;
        if (_deferredParamReadNames.add(name)) enqueued++;
      }
      if (enqueued > 0) {
        debugPrint(
          '⏸️ [参数按名请求] 全量加载中，已延后 $enqueued 个按名请求（累计${_deferredParamReadNames.length}个）',
        );
      }
      return;
    }
    // 已有缓存时不重复请求，减少无意义的 by-name 回包占用链路。
    final namesToRequest = <String>[];
    for (final raw in paramNames) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      if (_parameters.containsKey(name)) continue;
      namesToRequest.add(name);
    }
    if (namesToRequest.isEmpty) return;
    _trackFcScreenParamLoadStart(namesToRequest);
    final (targetSystem, targetComponent) = _mavlinkParamCommandTarget();
    const int paramIndexByName = -1; // MAVLink: -1 表示按 param_id 请求
    final pacing = fcParamByNamePacing;
    for (int i = 0; i < namesToRequest.length; i++) {
      final name = namesToRequest[i];
      // 批内按 stagger 错开，批与批之间再加一个停顿，避免连续灌满 BLE 写队列。
      final batchIndex = i ~/ pacing.batchSize;
      final delayMs = i * pacing.staggerMs + batchIndex * pacing.batchPauseMs;
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (!_connectionService.isConnected) return;
        MavlinkCommandBuilder.requestParamRead(
          _connectionService,
          targetSystem,
          targetComponent,
          name,
          paramIndexByName,
        );
      });
    }
    debugPrint(
      '📋 [参数按名请求] 已请求 ${namesToRequest.length} 个参数 '
      '(batch=${pacing.batchSize} stagger=${pacing.staggerMs}ms '
      'batchPause=${pacing.batchPauseMs}ms '
      '预计${estimateByNameRequestMs(namesToRequest.length)}ms)',
    );
  }

  /// 飞控设置子页按需拉参：按批发送 [PARAM_REQUEST_READ]（4G 数传默认更大错发间隔）。
  void requestParametersForScreen({
    required String screenId,
    required List<String> names,
    int batchSize = 12,
    int? staggerMs,
    bool forceRefresh = false,
  }) {
    if (names.isEmpty) return;
    if (isCrsfProtocol) {
      debugPrint('⚠️ [参数子页-$screenId] 当前协议不支持按名请求');
      return;
    }
    if (!_connectionService.isConnected) return;
    _ensureParameterCallbacksEnabled();

    if (forceRefresh) {
      invalidateParametersByNames(names);
    }

    if (_isLoadingParameters) {
      int enqueued = 0;
      for (final raw in names) {
        final name = raw.trim();
        if (name.isEmpty) continue;
        if (_deferredParamReadNames.add(name)) enqueued++;
      }
      if (enqueued > 0) {
        debugPrint('⏸️ [参数子页-$screenId] 全量加载中，已延后 $enqueued 个按名请求');
      }
      return;
    }

    final namesToRequest = <String>[];
    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      if (_parameters.containsKey(name)) continue;
      namesToRequest.add(name);
    }
    if (namesToRequest.isEmpty) {
      debugPrint('📋 [参数子页-$screenId] 所需参数已在缓存，跳过请求');
      return;
    }

    // 整包已完整（MAVFTP param.pck）时，清单里查不到的名字 = 该固件没有这个参数。
    //
    // 关键背景：FcSettingsParamManifest 的名字会被
    // ApParameterReadAliases.expandBidirectional 双向展开成「旧名 + 新名」两套
    // （如 BATT_CAPACITY ↔ BAT1_CAPACITY），而任何一版固件只存在其中一套，
    // 另一套永远不会回包。旧逻辑每次进子页都会为这套"不存在的名字"发请求，
    // _pendingFcScreenParamNames 非空 → isLoadingFcScreenParameters 为真 →
    // 页面显示整页「正在加载参数」，用户感受就是"参数都拉完了又要重新拉"。
    //
    // param.pck 解码后 _parameterCount == decoded.length == 缓存条数，
    // 所以「缓存条数 >= 总数」就是精确的"整包已齐"，此时无需再补任何名字。
    // 手动刷新（forceRefresh）不受此限制。
    if (!forceRefresh &&
        _parameterCount > 0 &&
        _parameters.length >= _parameterCount) {
      debugPrint(
        '📋 [参数子页-$screenId] 整包已齐（${_parameters.length}/$_parameterCount），'
        '清单中缺失的 ${namesToRequest.length} 个名字属于该固件不存在，跳过请求',
      );
      return;
    }

    // 每个名字最多自动重试 [_kFcScreenParamMaxAttempts] 次。
    //
    // 背景：BLE 链路上个别 PARAM_VALUE 会丢包，全量拉参结束后缓存里仍缺几个名字。
    // 旧逻辑每次进子页都会把这些"缺的名字"重新请求一遍并进入
    // isLoadingFcScreenParameters 状态 → 页面显示"正在同步参数"最多 8 秒
    // （超时清理）。用户感受就是"参数都加载完了，怎么又让我重新拉参"，
    // 蓝牙比 USB 明显得多（USB 不丢包）。
    // 连续 N 次没回包就认为该固件没有这个参数，不再自动请求；
    // 手动刷新（forceRefresh）会重置计数并重试。
    final cappedNames = <String>[];
    for (final name in namesToRequest) {
      final attempts = _fcScreenParamAttempts[name] ?? 0;
      if (!forceRefresh && attempts >= _kFcScreenParamMaxAttempts) {
        continue;
      }
      // 手动刷新重置预算，让用户随时能再试一次。
      _fcScreenParamAttempts[name] = forceRefresh ? 1 : attempts + 1;
      cappedNames.add(name);
    }
    if (cappedNames.isEmpty) {
      debugPrint(
        '📋 [参数子页-$screenId] 缺失参数已重试 $_kFcScreenParamMaxAttempts 次仍无回包，'
        '按"该固件无此参数"处理，跳过自动请求',
      );
      return;
    }
    namesToRequest
      ..clear()
      ..addAll(cappedNames);

    final requestGeneration = (_fcScreenRequestGenerations[screenId] ?? 0) + 1;
    _fcScreenRequestGenerations[screenId] = requestGeneration;
    final requestEpoch = _fcScreenRequestEpoch;
    bool isCurrentScreenRequest() =>
        _fcScreenRequestEpoch == requestEpoch &&
        _fcScreenRequestGenerations[screenId] == requestGeneration;

    _trackFcScreenParamLoadStart(namesToRequest);

    // BLE 且 MTU 够大时把按名请求的间隔压到 20ms（≈50 req/s）。
    // 60ms/条 是给「20 字节老模块」留的余量：一页 100 个参数要 6 秒，
    // 而 MTU 512 + 2M PHY 下单条 PARAM_VALUE 只要一个连接间隔（7.5~15ms）。
    // 门槛用 100 而不是 270：270 是「FTP 单帧 251 字节」的旧口径，
    // 与按名请求无关；iOS 固定 185、Android 常见 247/512 都应该走 20ms，
    // 只有 Windows win_ble（报不出 MTU，兜底 23）才落 60ms。
    // 漏回的参数仍由既有的补拉/刷新逻辑补齐，不会静默丢值。
    final effectiveStagger = staggerMs ??
        (_usesFcScreenManifestParams
            ? (_isBleConnection && _connectionService.bluetoothMtu >= 100
                ? 20
                : 60)
            : 25);
    final effectiveBatch = batchSize.clamp(1, 30);
    final (targetSystem, targetComponent) = _mavlinkParamCommandTarget();
    const int paramIndexByName = -1;

    if (_usesFcScreenManifestParams && namesToRequest.length >= 24) {
      _requestDataStreamsForParamLoading();
    }

    debugPrint(
      '📋 [参数子页-$screenId] 分批按名请求 ${namesToRequest.length} 个参数 '
      '(batch=$effectiveBatch stagger=${effectiveStagger}ms manifest=$_usesFcScreenManifestParams)',
    );

    for (
      int batchStart = 0;
      batchStart < namesToRequest.length;
      batchStart += effectiveBatch
    ) {
      final batchIndex = batchStart ~/ effectiveBatch;
      final batchEnd = (batchStart + effectiveBatch).clamp(
        0,
        namesToRequest.length,
      );
      final batchPauseMs =
          batchIndex * (effectiveBatch * effectiveStagger + 150);
      for (int i = batchStart; i < batchEnd; i++) {
        final name = namesToRequest[i];
        final delayMs = batchPauseMs + (i - batchStart) * effectiveStagger;
        Future.delayed(Duration(milliseconds: delayMs), () {
          if (!isCurrentScreenRequest() || !_connectionService.isConnected) {
            return;
          }
          MavlinkCommandBuilder.requestParamRead(
            _connectionService,
            targetSystem,
            targetComponent,
            name,
            paramIndexByName,
          );
        });
      }
    }

    if (_usesFcScreenManifestParams && namesToRequest.length >= 24) {
      final resumeDelayMs =
          (namesToRequest.length ~/ effectiveBatch + 1) *
              (effectiveBatch * effectiveStagger + 200) +
          500;
      Future.delayed(Duration(milliseconds: resumeDelayMs), () {
        if (isCurrentScreenRequest() &&
            _connectionService.isConnected &&
            !_isLoadingParameters &&
            _usesFcScreenManifestParams) {
          _requestDataStreams();
        }
      });
    }
  }

  /// 按 [FcSettingsParamManifest] 为飞控设置子页拉参（进入子页 / 刷新按钮）。
  void cancelPendingFcScreenParameterRequests() {
    _fcScreenRequestEpoch++;
  }

  void requestFcScreenParameters(
    String screenId, {
    bool forceRefresh = false,
    int? mavType,
  }) {
    if (!forceRefresh && _isDtuCloudLink && _dtuFullParameterCacheReady) {
      debugPrint('📋 [4G数传] 已全量拉参，跳过子页 $screenId 按需拉参（使用全部参数缓存）');
      return;
    }
    if (!FcSettingsParamManifest.shouldAutoLoadOnVisit(screenId)) return;
    final names = FcSettingsParamManifest.forScreen(
      screenId,
      mavType ?? _telemetryData.mavType,
    );
    if (names.isEmpty) return;
    requestParametersForScreen(
      screenId: screenId,
      names: names,
      forceRefresh: forceRefresh,
    );
  }

  /// 飞控设置子页「刷新」：失效缓存后重新按 manifest 拉参。
  void refreshFcScreenParameters(String screenId, {int? mavType}) {
    requestFcScreenParameters(screenId, forceRefresh: true, mavType: mavType);
  }

  /// 飞控设置 UI 统一入口：4G / BLE 按子页 manifest；其它链路按名刷新。
  ///
  /// USB / TCP / UDP 在连接时已完成全量拉参，但子页切换会让非保活子页的
  /// State 重建并再次调用本入口。若仍退化成 [requestParameterList]，会清空
  /// 整份参数缓存并重新全量下载，所有子页随即弹出「正在刷新参数」整页遮罩
  /// （USB 防抖仅 2 秒，切页几乎必然放行）。
  ///
  /// 缓存已全量就绪且不是强制/手动刷新时，改为按子页 manifest 按名补缺：
  /// 已缓存的参数不失效、不删除，只请求真正缺失的名字，既不触发整页加载态
  /// 也不会因飞控不回包而把已有参数弄丢。导入/重启等流程会先清空缓存，
  /// 此时判定不成立，仍按原行为走全量拉参；显式 [forceRefresh] /
  /// [manualRefresh] 同样不受影响。
  void requestParamsForFcUi(
    String screenId, {
    bool forceRefresh = false,
    bool manualRefresh = false,
  }) {
    if (_usesFcScreenManifestParams && !manualRefresh) {
      if (forceRefresh) {
        refreshFcScreenParameters(screenId);
      } else {
        requestFcScreenParameters(screenId);
      }
      return;
    }
    if (!forceRefresh &&
        !manualRefresh &&
        fcParamCacheIsComplete(
          cachedCount: _parameters.length,
          declaredCount: _parameterCount,
        )) {
      debugPrint(
        '📋 [参数子页-$screenId] 全量缓存 ${_parameters.length}/$_parameterCount 已就绪，'
        '改为按名补缺，避免清空缓存全量重拉',
      );
      requestFcScreenParameters(screenId);
      return;
    }
    requestParameterList(force: forceRefresh, manualRefresh: manualRefresh);
  }

  void _ensureParameterCallbacksEnabled() {
    // 如果参数回调被置空（例如 reset/导入/重启流程），在合适的时机自动恢复。
    final needsRestore =
        _mavlinkParser.onParameterReceived == null ||
        _mavlinkParser.adapterListener.onParameterValueReceived == null;
    if (needsRestore) {
      debugPrint('🔧 [参数回调] 检测到参数回调未设置，自动恢复参数接收回调');
      resumeParameterRefresh();
    }
  }

  /// 清空参数列表并停止参数接收（用于导入参数时）
  void clearParametersAndStopRefresh() {
    // 先置空回调，避免清空过程中仍有 PARAM_VALUE 写回
    _mavlinkParser.onParameterReceived = null;
    _mavlinkParser.adapterListener.onParameterValueReceived = null;
    _parameters.clear();
    _parameterTypes.clear();
    _parameterCount = 0;
    _parameterLoaded = 0;
    _receivedParamIndices.clear();
    // 缓存被整体清空（重连/导入/重启流程）后，之前"重试超限"的记录必须作废，
    // 否则新会话里这些参数永远不会被自动请求。
    _fcScreenParamAttempts.clear();
    _lastParamReceivedTime = null;
    _lastParamProgressTime = null;
    _lastParamStallRetryTime = null;
    _paramStallRetryCount = 0;
    _isLoadingParameters = false;
    _paramBackgroundGapFill = false;
    _paramDownloadStartAt = null;
    _paramFirstValueAt = null;
    _paramLastRateLogAt = null;
    _paramRateSnapshotCount = 0;
    _paramSlowWindowWarnAt = null;
    _lastByNameParamResponseLogAt = null;
    _paramLoadTimeoutTimer?.cancel();
    _paramLoadTimeoutTimer = null;
    _bleGapFillTimer?.cancel();
    _bleGapFillTimer = null;
    _deferredParamReadNames.clear();
    _dtuFullParameterCacheReady = false;
    _clearFcScreenParamLoadState();
    notifyListeners();
  }

  /// 恢复参数接收（导入完成后或重启后）
  void resumeParameterRefresh() {
    // 恢复参数接收回调（使用与初始化时相同的逻辑）
    _mavlinkParser.onParameterReceived = (count, index) {
      final envelope = _mavlinkParser.adapterListener.currentEnvelope;
      if (envelope == null || !_isEnvelopeForParamReception(envelope)) return;
      // 更新最后一次收到参数的时间
      _lastParamReceivedTime = DateTime.now();
      _recordParamLoadEvent('param_value_messages');
      if (_paramFirstValueAt == null && _paramDownloadStartAt != null) {
        _paramFirstValueAt = _lastParamReceivedTime;
        _recordParamLoadEvent('first_param_value');
      }

      // 关键修复：验证参数总数是否合理
      const int maxReasonableParamCount = 5000;
      const int invalidParamCountThreshold = 65535; // uint16最大值

      // 检查不合理的值：大于5000、等于或大于65535（uint16最大值）、或等于65536（溢出值）
      if (count > maxReasonableParamCount ||
          count >= invalidParamCountThreshold ||
          count == 65536) {
        // 如果当前没有有效的参数总数，且已接收参数数量大于0，使用已接收数量作为估算
        if (_parameterCount == 0 && _parameterLoaded > 0) {
          _parameterCount = _parameterLoaded;
        }
      } else {
        // 忽略可疑过小的总数（中继/外设回包），避免过早判定「加载完成」。
        if (count > _parameterCount && count >= _minPlausibleFullParamCount) {
          _parameterCount = count;
        }
      }

      const int maxReasonableParamIndex = 5000;
      const int invalidParamIndexThreshold = 65535;
      final bool isSequentialParamIndex =
          index >= 0 &&
          index < invalidParamIndexThreshold &&
          index <= maxReasonableParamIndex;
      if (isSequentialParamIndex) {
        _receivedParamIndices.add(index);
      }

      // 使用“唯一index数量”和“已存储参数数量”的较大值更新进度，避免 BLE 乱序导致 index+1 虚高。
      final observedByIndex = _receivedParamIndices.length;
      final observedByStorage = _parameters.length;
      _parameterLoaded = observedByStorage > observedByIndex
          ? observedByStorage
          : observedByIndex;

      // 检查是否完成：优先基于“唯一索引数/实际存储数”，避免仅凭最大 index 提前完成。
      final effectiveCount = _parameterCount > 0 && _parameterCount <= 5000
          ? _parameterCount
          : null;
      if (effectiveCount != null &&
          (_receivedParamIndices.length >= effectiveCount ||
              _parameters.length >= effectiveCount)) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (_isLoadingParameters &&
              (_receivedParamIndices.length >= effectiveCount ||
                  _parameters.length >= effectiveCount)) {
            _tryCompleteOrStartBleGapFill();
          }
        });
      }

      if (_isLoadingParameters) {
        _throttleParamLoadNotifyListeners();
      } else {
        notifyListeners();
      }
    };

    _mavlinkParser
        .adapterListener
        .onParameterValueReceived = (paramId, paramValue, paramType) {
      final envelope = _mavlinkParser.adapterListener.currentEnvelope;
      if (envelope == null || !_isEnvelopeForParamReception(envelope)) return;
      _parameters[paramId] = paramValue;
      _parameterTypes[paramId] = paramType;
      _recordParamLoadEvent('param_values_stored');
      _noteFcScreenParamReceived(paramId);
      if (_isLoadingParameters) {
        _throttleParamLoadNotifyListeners();
      } else {
        _throttledNotifyListeners(isCritical: false);
      }
    };
  }

  void _onVideoPlaybackActiveChanged(bool active) {
    if (!active || !_connectionService.isConnected) return;
    if (_isLoadingParameters) return;
    if (!_shouldRequestMavlinkStreams) return;
    final kind = _linkKind;
    if (kind == LinkKind.ble ||
        kind == LinkKind.spp ||
        kind == LinkKind.dtuCloud ||
        kind == LinkKind.usb) {
      // 所有会走 511 的链路都只能走 511：REQ_DATA_STREAM(ALL) 会把预算整体
      // 冲掉，且 ArduPlane 会把它写进 EEPROM（2026-12-04）。
      _applyStreamBudget(force: true);
      return;
    }
    _requestDataStreamsAtHz(_resolveRequestStreamHz());
  }

  /// 命令成功回调（用于显示SnackBar）
  Function(String)? onCommandSuccess;

  /// 电机测试 COMMAND_ACK 回调（command=209），result 为 MAV_RESULT 枚举值。
  void Function(int result)? onMotorTestCommandAck;

  /// PX4 ESC 校准 STATUSTEXT（前缀 `[cal]`）回调，由 [EscCalibrationPanel] 注册。
  void Function(String text)? onEscCalibrationStatustext;

  /// ArduPilot 启动 RCOut 输出模式 Banner（STATUSTEXT `RCOut:...`）。
  RcOutBannerModel _rcOutBanner = RcOutBannerModel.empty;
  RcOutBannerModel get rcOutBanner => _rcOutBanner;

  /// 标记命令已发送（用于超时处理）
  /// [command] 命令ID（如241=MAV_CMD_PREFLIGHT_CALIBRATION）
  void markCommandSent(int command) {
    _pendingCommand = command;
    _commandSentTime = DateTime.now();
    final selected = _activeDisplayVehicle;
    final sys = selected?.systemId ?? missionTargetSystemId;
    final comp = selected?.componentId ?? missionTargetComponentId;
    final connectionId = selected?.connectionId;
    MavlinkNetwork.instance
        .vehicleFor(connectionId: connectionId, systemId: sys)
        ?.commands
        .begin(componentId: comp, command: command);
    // String commandName = _getCommandName(command); // 未使用，已移除

    // debugPrint('🔖 [命令标记] 标记命令$command ($commandName)为待确认状态，时间: $_commandSentTime');
    // debugPrint('🔖 [命令标记] _pendingCommand=$_pendingCommand');

    // 取消之前的超时定时器（如果有）
    _commandTimeoutTimer?.cancel();

    // 设置新的超时定时器
    _commandTimeoutTimer = Timer(_commandTimeout, () {
      if (_pendingCommand == command) {
        // debugPrint('⚠️ [命令超时] 命令$command ($commandName)在${_commandTimeout.inSeconds}秒内未收到确认');
        _pendingCommand = null;
        _commandSentTime = null;
        notifyListeners();
      }
    });
  }

  /// 兼容路由/设置页调用点；遥测在构造器中已同步完成全量初始化。
  Future<void> ensureFullInit() => Future<void>.value();

  TelemetryProvider() {
    _instance = this;
    _mavlinkParser.onInboundMessage = _silenceUnlistedStream;
    _connectionService.linkTelemetrySnapshot = () => LinkTelemetrySnapshot(
      hasMavlinkHeartbeat: _hasReceivedHeartbeat,
      autopilotType: _telemetryData.autopilotType,
      systemId: _telemetryData.systemId,
    );
    // 协议改判（unknown → MSP / MAVLink → MSP）必须通知 UI。
    // 纯 MSP 链路是「有问才答」的静默链路，不会推送 MAVLink 遥测；如果不在这里
    // 主动 notify，设备详情页会一直停留在初帧的 MAVLink 布局上 —— 表现为
    // 「连的是 INAV，却显示 Autopilot: --、等待飞控响应…、姿态全 0」。
    // 该流是 sync broadcast，延后一拍发通知，避免在协议定案的调用栈里同步 build。
    _protocolDetectedSub =
        _connectionService.onProtocolDetectedStream.listen((_) {
      scheduleMicrotask(() {
        if (_disposedForNotify) return;
        notifyListeners();
      });
      // MSP 链路没有 STATUSTEXT，固件名/版本要主动问飞控，
      // 否则设备详情页底部的「飞控 / 固件版本」永远是 `--`。
      if (_connectionService.detectedProtocol == ProtocolType.msp) {
        unawaited(_refreshMspFirmwareInfoForUi());
      }
    });
    _connectionService.onAetDatalinkDetected = () {
      if (!_connectionService.isConnected) return;
      debugPrint('📡 [数据流] 已识别数传 USB，改低带宽流');
      CrashLogService.instance.recordEvent(
        'aet_dl_streams',
        'switch_to_low_bw',
      );
      if (_isLoadingParameters) {
        _requestDataStreamsForParamLoading();
      } else {
        _requestDataStreams();
      }
    };

    // USB 端口类型（飞控直连 vs USB 转串口数传）确认后重算链路档位。
    //
    // PnP 查询是异步的：连上时先按 unknown（波特率兜底）跑，几秒内
    // 元数据回来才定档。没有这个回调，判错一次就要等到下次重连才纠正。
    _connectionService.onUsbPortKindChanged = () {
      if (!_connectionService.isConnected || !_isUsbLink) return;
      final kind = _connectionService.usbPortKind;
      final slow = _isSlowSerialLink;
      debugPrint(
        '🔍 [链路档位] USB 确认：${UsbPortClassifier.labelOf(kind)} → '
        '${slow ? "数传低速（511 精细预算）" : "直连高速（50Hz 全流）"}',
      );
      if (_isLoadingParameters) return;
      _streamBudgetApplied = false;
      if (slow) {
        // 从数传默认档重新开始，别把上一台设备的降档结论带过来。
        _slowSerialAttitudeHz = _slowSerialAttitudeSteps.first;
        // 这里不再用 REQUEST_DATA_STREAM 先"压底噪"：ArduPlane 会把这组
        // 速率写进 EEPROM，压到 2Hz 等于把用户的 SR 配置永久改成 2。
        // 511 逐条下发本身就够用（且可被后续覆盖）。
        _applyStreamBudget(force: true);
      } else {
        // 之前可能按 unknown 下过 511 低频，这里恢复常规高速流。
        _requestDataStreamsImmediately();
      }
    };
    _bootstrapGroundStation();
  }

  void _bootstrapGroundStation() {
    RemoteIdOutboundService.instance.bindTelemetryProvider(this);
    if (LatencyProbe.enabled) {
      Timer.periodic(const Duration(seconds: 6), (_) {
        if (!_connectionService.isConnected || _isLoadingParameters) return;
        if (!_hasReceivedHeartbeat) return;
        final fc = resolveMavlinkAutopilotCommandTarget();
        if (fc.$1 <= 0) return;
        LatencyProbe.markPing();
        final frame = MavlinkCommandBuilder.buildCommandLong(
          fc.$1,
          fc.$2,
          512,
          148,
          0,
          0,
          0,
          0,
          0,
          0,
        );
        unawaited(_connectionService.sendData(frame));
      });
    }
    unawaited(_flightLogService.ensureAutoRecordPrefsLoaded());

    try {
      // 初始化CRSF解析器（使用共享的TelemetryData）
      _crsfParser = CrsfParser(_telemetryData);
      _crsfParser.onDataUpdated = () {
        // CRSF解析器直接更新telemetryData，需要手动通知UI更新
        if (!_crsfFirstFrameFlushed) {
          _crsfFirstFrameFlushed = true;
          flushPendingUiUpdates();
        }
        // 使用关键数据节流（与姿态同档），保证 CRSF 连接后界面刷新跟手
        _throttledNotifyListeners(isCritical: true);
      };

      AppPerformanceHints.onVideoPlaybackActiveChanged =
          _onVideoPlaybackActiveChanged;

      // debugPrint('🔧 [TelemetryProvider] 开始初始化...');
      _initialize();
      // 延迟初始化语音服务，等Apply完全启动后再初始化（Android 11上TTS服务需要更多时间）
      // 这样可以避免在TTS服务未准备好时尝试绑定引擎
      Future.delayed(const Duration(seconds: 2), () {
        _voiceService.init().then((_) {
          // 初始化完成后，延迟测试一下TTS是否工作（可选，用于调试）
          // Future.delayed(const Duration(seconds: 3), () {
          //   _voiceService.testSpeak();
          // });
        });
      });
      // debugPrint('🔧 [TelemetryProvider] _initialize()完成');

      // 设置飞行模式变化回调（用于语音播报，参考TelemetryService.java的onFlyModeData方法）
      _mavlinkParser
          .adapterListener
          .onFlyModeChanged = (bool armed, FlyMode? firstFlightMode) {
        // 处理飞行模式变化播报（参考TelemetryService.java的handleModeChangeAnnouncement方法）
        // 传递 mavType 以区分固定翼 LOITER=盘旋模式、多旋翼 LOITER=悬停模式
        _voiceService.broadcastFlightMode(
          firstFlightMode,
          mavType: telemetryData.mavType,
        );
        // 处理解锁状态变化播报（参考TelemetryService.java的handleFlyModeChange方法）
        _voiceService.broadcastArmedStatus(armed);
      };
      // 方案 A：注入 suppress 回调，adapter 在更新 baseMode 前强制清除 armed 位，从数据源避免误显示「已解锁」
      _mavlinkParser.adapterListener.isSuppressLockStateUpdate = () =>
          _suppressLockStateUpdate;

      // 设置FTP响应处理回调（必须转发到共享实例，否则 uarts.txt 永远读不到）
      _mavlinkParser.adapterListener.onFileTransferProtocolReceived =
          (Uint8List payload) {
            _handleFtpResponseFrom(_mavlinkParser.adapterListener, payload);
          };

          // 设置ATTITUDE消息接收回调（用于频率统计）
      _mavlinkParser.adapterListener.onAttitudeMessageReceived = () {
        _updateAttitudeMessageStatistics();
      };

      // 设置RC消息接收回调（用于RC信号丢失判定）
      _mavlinkParser.adapterListener.onRcChannelsMessageReceived = () {
        _lastRcChannelsTime = DateTime.now();
      };

      _mavlinkParser.onStandardHeartbeatSeen = () {
        _stopHighLatencyOnlyDetection();
      };
      _mavlinkParser.onHighLatencyOnlyLinkSeen = (systemId, componentId) {
        _maybeActivateHighLatencyLink(
          reason: 'hl_message',
          systemId: systemId,
          componentId: componentId,
        );
      };

      _mavlinkParser.onVideoStreamInformation = (uri, streamType, encoding) {
        unawaited(
          MavlinkVideoAutostreamService.apply(
            uri,
            streamType,
            encoding: encoding,
          ),
        );
      };

      // 设置UI更新回调（完全移植自Android工程，每个消息类型回调都立即更新UI）
      // 参考：MainActivity.java 第373行 runOnUiThread(() -> { updateStatusBar(); })
      // debugPrint('🔧 [TelemetryProvider] 设置onDataUpdated回调...');
      _mavlinkParser.setOnDataUpdatedCallback((bool isCritical) {
        _mainUiParseUpdateCount++;
        // 2026-11-30：修正延迟统计起点漂移。原用 _lastInboundPacketAt
        // （每个 stream 包都更新），而 notify 只在某些消息触发，若一包里
        // 关键消息在前、其它消息在后，起点被后续包覆盖 → 延迟被低估。
        // 改为在解析层回调（microtask 合并后、最接近 UI notify 的点）记录。
        _lastCriticalDataAt = DateTime.now();
        final sel = _activeDisplayVehicle;
        if (sel?.connectionId != null) {
          return;
        }

        _recordFlightTrailSampleFromMainParserIfApplicable();

        final parsedForGate = _mavlinkParser.telemetryData;
        if (!_shouldApplyMainParserHudUpdate(parsedForGate)) {
          return;
        }
        final nowForSync = DateTime.now();
        final syncThrottle = isCritical
            ? (AppPerformanceHints.criticalTelemetryThrottle <
                      const Duration(milliseconds: 33)
                  ? const Duration(milliseconds: 33)
                  : AppPerformanceHints.criticalTelemetryThrottle)
            : _uiUpdateThrottle;
        if (_lastTelemetrySyncTime != null &&
            nowForSync.difference(_lastTelemetrySyncTime!) < syncThrottle) {
          _hasSkippedTelemetrySync = true;
          return;
        }
        _lastTelemetrySyncTime = nowForSync;
        final effectiveCritical = isCritical || _hasSkippedTelemetrySync;
        _hasSkippedTelemetrySync = false;
        if (!_usbFirstUiUpdateLogged &&
            _connectionService.currentType == ConnectionType.usb &&
            _usbFirstInboundAt != null &&
            kDebugMode) {
          final dt = DateTime.now()
              .difference(_usbFirstInboundAt!)
              .inMilliseconds;
          debugPrint(
            '🧪 [USB延迟探针] stage=ui_update_first dt_from_stream=${dt}ms',
          );
          _usbFirstUiUpdateLogged = true;
        }
        // 统计：记录主界面刷新
        _updateMainUiRefreshStatistics(effectiveCritical);

        // 设置界面输入框有焦点时大幅节流，避免主线程被遥测刷新占满导致 Android 上点击输入框 ANR/崩溃
        // 例外：suppress 期间不提前返回，必须执行 baseMode 同步和 notify，否则界面会持续显示「已解锁」
        if (!_suppressLockStateUpdate &&
            SettingsInputFocusScope.hasFocus.value) {
          final now = DateTime.now();
          if (_lastNotifyWhenSettingsFocused != null &&
              now.difference(_lastNotifyWhenSettingsFocused!) <
                  _settingsFocusThrottle) {
            return;
          }
          _lastNotifyWhenSettingsFocused = now;
        }

        // 直接接收isCritical参数，避免标志被覆盖的问题

        // 同步遥测数据（从解析器复制到当前遥测数据，用于UI显示）
        final parsed = _mavlinkParser.telemetryData;
        // debugPrint('🔄 [TelemetryProvider] onDataUpdated回调被触发: voltage=${parsed.voltageBattery}mV, current=${parsed.currentBattery}cA, roll=${parsed.roll.toStringAsFixed(4)}rad, pitch=${parsed.pitch.toStringAsFixed(4)}rad'); // 已关闭：频繁日志

        // 记录关键数据变化（用于调试）
        final oldFlyMode = _telemetryData.currentFlyMode;
        // final oldVoltage = _telemetryData.voltageBattery; // 未使用，已移除
        // final oldCurrent = _telemetryData.currentBattery; // 未使用，已移除
        // final oldRoll = _telemetryData.roll; // 未使用，已移除（修复：移除阈值检查，确保实时更新）
        // final oldPitch = _telemetryData.pitch; // 未使用，已移除（修复：移除阈值检查，确保实时更新）
        // final oldYaw = _telemetryData.yaw; // 未使用，已移除（修复：移除阈值检查，确保实时更新）
        final oldAltitude = _telemetryData.altitude;
        final oldSpeed = _telemetryData.groundSpeed;

        // 基础GPS和位置数据
        _telemetryData.latitude = parsed.latitude;
        _telemetryData.longitude = parsed.longitude;
        _telemetryData.altitude = parsed.altitude;
        _telemetryData.relativeAltitude = parsed.relativeAltitude;
        _telemetryData.gpsFixType = parsed.gpsFixType;
        _telemetryData.satellitesVisible = parsed.satellitesVisible;
        _telemetryData.gpsEph = parsed.gpsEph;
        _telemetryData.gpsEpv = parsed.gpsEpv;
        _telemetryData.groundSpeed = parsed.groundSpeed;
        _telemetryData.airSpeed = parsed.airSpeed;
        _telemetryData.courseOverGround = parsed.courseOverGround;

        // 姿态数据
        // 注意：roll和pitch已经在MavlinkAdapterListener中更新（通过onRollData和onPitchData回调）
        // 这里只需要同步yaw数据，roll和pitch已经是最新的
        // 修复：移除阈值检查，确保roll和pitch实时更新（与yaw保持一致）
        // roll和pitch数据已经在MavlinkAdapterListener中标记为isCritical: true，这里直接同步即可
        // 关键：这些数据只来自飞控消息（ATTITUDE, HEARTBEAT等）
        _telemetryData.roll = parsed.roll;
        _telemetryData.pitch = parsed.pitch;
        _telemetryData.yaw = parsed.yaw;
        _telemetryData.rollSpeed = parsed.rollSpeed;
        _telemetryData.pitchSpeed = parsed.pitchSpeed;
        _telemetryData.yawSpeed = parsed.yawSpeed;

        // 电池数据
        _telemetryData.voltageBattery = parsed.voltageBattery;
        _telemetryData.currentBattery = parsed.currentBattery;
        _telemetryData.batteryRemaining = parsed.batteryRemaining;
        _telemetryData.load = parsed.load;
        _telemetryData.throttle = parsed.throttle;
        _telemetryData.currentConsumedMah = parsed.currentConsumedMah;

        // RC通道数据
        // 关键修复：RC信号“是否丢失”仅基于最后一次收到RC消息（RC_CHANNELS/RC_CHANNELS_RAW）的时间戳
        // 该时间戳由 MavlinkOfficialParser 在收到RC消息时，通过 adapterListener.onRcChannelsMessageReceived 回调更新
        // RC 丢失：STATUSTEXT 明确 failsafe，或飞控侧 RC 不健康（见 RcLinkHealth）。
        // 不再用「N 秒未收到 RC_CHANNELS」单独判丢失——GCS 链路常不下发 RC 消息。
        final isRcSignalLost =
            _isRcFailsafeIndicatedNow() || !RcLinkHealth.isGcsRcLinkOk(parsed);

        // 如果RC信号丢失（超过3秒未收到消息），强制RSSI为0；否则使用解析出的RSSI值
        // 关键：即使通道数据为0，只要RSSI有效，就使用RSSI值（参考工程行为）
        _telemetryData.rssi = isRcSignalLost ? 0 : parsed.rssi;
        _telemetryData.lq = isRcSignalLost ? 0 : parsed.lq;
        _telemetryData.linkQualityGcs = parsed.linkQualityGcs;
        _telemetryData.rcChannelCount = parsed.rcChannelCount;
        _telemetryData.rcChannels = List.from(parsed.rcChannels);

        // 速度数据
        _telemetryData.vx = parsed.vx;
        _telemetryData.vy = parsed.vy;
        _telemetryData.vz = parsed.vz;
        _telemetryData.heading = parsed.heading;

        // 系统信息
        // 关键：这些数据只来自飞控消息（HEARTBEAT, messageId=0）
        // baseMode包含解锁状态（ARMED标志位），只从飞控的HEARTBEAT消息更新
        _telemetryData.systemId = parsed.systemId;
        _telemetryData.componentId = parsed.componentId;
        // ArduPilot 参数表在 AUTOPILOT1 上；中继心跳会改成 255/6，但 PARAM 仍应对 1/1（或实际 autopilot sysid）
        const int mavCompIdAutopilot1 = 1;
        if (parsed.componentId == mavCompIdAutopilot1 && parsed.systemId > 0) {
          _autopilotParamListSystemId = parsed.systemId;
          _autopilotParamListComponentId = mavCompIdAutopilot1;
        }
        // 方案 C：优先处理 baseMode，suppress 时直接清除 armed 位，再交给防抖逻辑
        // 飞控重启但连接未断开时，第一条 HEARTBEAT 可能误带解锁位，忽略其解锁位避免垂起参数二次重启后误显示“已解锁”
        final now = DateTime.now();
        final isFirstAfterLongGap =
            _lastHeartbeatReceivedTime == null ||
            now.difference(_lastHeartbeatReceivedTime!) >
                _heartbeatGapForArmedClear;
        _lastHeartbeatReceivedTime = now;
        int baseModeToApply = parsed.baseMode;
        if (isFirstAfterLongGap) {
          baseModeToApply = baseModeToApply & ~0x80;
        }
        if (_suppressLockStateUpdate && (baseModeToApply & 0x80) != 0) {
          baseModeToApply = baseModeToApply & ~0x80;
        }
        // 仅当Apply值/首包/suppress 变化或距上次打印超过节流时间才打印，避免每条 HEARTBEAT 刷屏
        if (kDebugMode &&
            (_suppressLockStateUpdate || (baseModeToApply & 0x80) != 0)) {
          final changed =
              _lastLockStateLogApplied != baseModeToApply ||
              _lastLockStateLogFirstAfterGap != isFirstAfterLongGap ||
              _lastLockStateLogSuppress != _suppressLockStateUpdate;
          final throttleExpired =
              _lastLockStateLogTime == null ||
              now.difference(_lastLockStateLogTime!) > _lockStateLogThrottle;
          if (changed || throttleExpired) {
            _lastLockStateLogApplied = baseModeToApply;
            _lastLockStateLogFirstAfterGap = isFirstAfterLongGap;
            _lastLockStateLogSuppress = _suppressLockStateUpdate;
            _lastLockStateLogTime = now;
            debugPrint(
              '🔒 [锁定状态] HEARTBEAT baseMode=0x${parsed.baseMode.toRadixString(16)} → Apply=${baseModeToApply.toRadixString(16)} firstAfterGap=$isFirstAfterLongGap suppress=$_suppressLockStateUpdate',
            );
          }
        }
        // 解锁状态防抖：高频蓝牙（如 MLRS）下 HEARTBEAT 可能丢包/乱序导致 base_mode 瞬时错误，界面在“已锁定/已解锁”间跳动
        _applyBaseModeWithArmedDebounce(baseModeToApply);
        _telemetryData.customMode = parsed.customMode;
        // 与解析器侧一致：飞行模式枚举仅由 HEARTBEAT 解码写入 parser.telemetryData，须同步到主份遥测，否则顶栏仍走 customMode+mavType 后备（六轴/八轴等 type≠2 会显示 UNKNOWN）
        _telemetryData.currentFlyMode = parsed.currentFlyMode;
        _telemetryData.systemStatus = parsed.systemStatus;
        _telemetryData.mavType = parsed.mavType;
        // 切换到 AUTO/GUIDED/RTL 等航点模式时，自动从飞控请求航点更新主界面地图
        final nowForAuto = DateTime.now();
        final isWaypointMode = _isWaypointUsingMode(
          parsed.customMode,
          parsed.mavType,
        );
        final wasWaypointMode =
            _lastCustomModeForAutoDownload != null &&
            _isWaypointUsingMode(
              _lastCustomModeForAutoDownload!,
              parsed.mavType,
            );
        _lastCustomModeForAutoDownload = parsed.customMode; // 先更新，供下次比较
        if (isWaypointMode && !wasWaypointMode) {
          final lastDownload = _lastAutoModeDownloadTime;
          if (lastDownload == null ||
              nowForAuto.difference(lastDownload) > _autoModeDownloadDebounce) {
            _lastAutoModeDownloadTime = nowForAuto;
            Future.delayed(const Duration(milliseconds: 500), () {
              if (_connectionService.isConnected) {
                downloadMissionFromFc();
                debugPrint('📍 [AUTO模式] 切换到航点模式，已自动请求下载航点');
              }
            });
          }
        }
        _telemetryData.autopilotType = parsed.autopilotType;
        _telemetryData.lastUpdate = parsed.lastUpdate;
        if (parsed.latitude.abs() > 1e-6 || parsed.longitude.abs() > 1e-6) {
          _primaryHudLastPositionUpdate = DateTime.now();
        }
        _primaryHudLastHeartbeat = _lastHeartbeatReceivedTime;
        _telemetryData.openDroneIdArmStatus = parsed.openDroneIdArmStatus;
        _telemetryData.openDroneIdArmError = parsed.openDroneIdArmError;
        _connectionService.reconcileMisclassifiedMspLink(
          hasMavlinkHeartbeat: _hasReceivedHeartbeat,
          autopilotType: parsed.autopilotType,
          systemId: parsed.systemId,
        );

        // 关键修复：检测HEARTBEAT消息（通过systemId和componentId是否有效）
        // 当收到有效的systemId和componentId时，说明已收到HEARTBEAT消息
        if (!_hasReceivedHeartbeat &&
            parsed.systemId > 0 &&
            parsed.componentId > 0) {
          _hasReceivedHeartbeat = true;
          debugPrint(
            '✅ [HEARTBEAT检测] 已收到有效HEARTBEAT: systemId=${parsed.systemId}, componentId=${parsed.componentId}',
          );
          _connectionService.reconcileMisclassifiedMspLink(
            hasMavlinkHeartbeat: true,
            autopilotType: parsed.autopilotType,
            systemId: parsed.systemId,
          );

          // 如果正在等待HEARTBEAT，触发待处理的参数请求
          if (_pendingParamRequest != null) {
            debugPrint('📋 [参数请求] HEARTBEAT已收到，执行待处理的参数请求');
            final request = _pendingParamRequest;
            _pendingParamRequest = null;
            _heartbeatWaitTimer?.cancel();
            _heartbeatWaitTimer = null;
            // 参数首包时延优化：USB 直接快速发起，其它链路保留轻微缓冲。
            final delay = _isUsbConnection
                ? const Duration(milliseconds: 80)
                : const Duration(milliseconds: 300);
            Future.delayed(delay, () {
              if (_connectionService.isConnected) {
                request?.call();
              }
            });
          }

          // 优化：在收到HEARTBEAT后确认数据流请求（使用正确的systemId和componentId）
          // 这确保了数据流请求使用正确的目标ID，符合MAVLink最佳实践
          // 延迟300ms确保HEARTBEAT处理完成
          Future.delayed(const Duration(milliseconds: 300), () {
            if (_connectionService.isConnected && _hasReceivedHeartbeat) {
              if (_isLoadingParameters) {
                debugPrint('⏸️ [数据流确认] 参数加载中，跳过HEARTBEAT后的额外数据流确认请求');
                return;
              }
              debugPrint(
                '🔄 [数据流确认] HEARTBEAT已收到，确认数据流请求（使用正确的systemId=${parsed.systemId}和componentId=${parsed.componentId}）',
              );
              // 关键优化：使用立即请求方法，无延迟，提升BLE刷新速度
              _requestDataStreamsImmediately();

              // 额外使用SET_MESSAGE_INTERVAL精确控制ATTITUDE消息频率（参数加载阶段跳过，避免抢占带宽）
              Future.delayed(const Duration(milliseconds: 200), () {
                if (_connectionService.isConnected && !_isLoadingParameters) {
                  final kind = _linkKind;
                  final isConstrained =
                      kind == LinkKind.ble ||
                      kind == LinkKind.spp ||
                      kind == LinkKind.dtuCloud;
                  if (isConstrained) {
                    // 受限链路：整表下发（姿态提频、杂项关闭），
                    // 不再只设 ATTITUDE 一条 —— 只设一条时杂项照样占满带宽。
                    _applyStreamBudget();
                  } else if (_usesConstrainedTelemetryStream ||
                      _isUserLimitedStreamRate) {
                    // AET 数传 USB 或用户手动限速：仅设 ATTITUDE 间隔，
                    // 不再 50Hz 三连发(ATTITUDE/RC/SERVO)，避免飞控报 "MSG ID 30 TOO FAST"。
                    _requestAttitudeMessageIntervalAtHz(
                      _resolveRequestStreamHz().toDouble(),
                    );
                  } else {
                    _requestAttitudeMessageInterval();
                    _requestRcChannelsMessageInterval();
                    _requestServoOutputRawMessageInterval();
                  }
                }
              });

              // 4G / BLE：尽早写 SR1+，避免仅 REQUEST_DATA_STREAM 被飞控忽略导致低频
              Future.delayed(
                Duration(
                  milliseconds: _usesConstrainedTelemetryStream ? 800 : 3000,
                ),
                () {
                  if (_connectionService.isConnected &&
                      _hasReceivedHeartbeat &&
                      !_isLoadingParameters) {
                    _checkAndSetStreamRateParametersForActivePort();
                  }
                },
              );
            }
          });
        }

        // 初始化或更新FTP服务（当系统ID和组件ID有效时）
        if (parsed.systemId > 0 && parsed.componentId > 0) {
          if (_ftpService == null) {
            _initFtpService();
          }
          // 仅在没有手动覆盖时用 HEARTBEAT 更新 MissionService 目标，避免 1/1 覆盖用户设置的 57/1（MLRS）
          if (!hasMissionTargetOverride) {
            _missionService.setTarget(parsed.systemId, parsed.componentId);
          }
        }

        // 检查报警（速度、电压、高度低于设定值时报警）
        // 根据遥测设置选择使用地速或空速
        if (_storageService.isInitialized) {
          final isArmed = _telemetryData.isArmed; // 获取飞机解锁状态
          final speedTypeIndex = _storageService.getInt(
            'speed_type',
            0,
          ); // 0=ground, 1=air
          final speedKmh = speedTypeIndex == 1
              ? _telemetryData.airSpeedKmh
              : _telemetryData.speedKmh;
          final voltage = _telemetryData.voltage; // 使用电压（单位：V）
          final altitudeM = _telemetryData.relativeAltitudeM; // 使用相对高度（米）

          _voiceService.checkSpeedAlarm(speedKmh, isArmed);
          _voiceService.checkVoltageAlarm(voltage, isArmed);
          _voiceService.checkAltitudeAlarm(altitudeM, isArmed);
        }

        // ========== 新增字段同步 ==========

        // 命令确认相关
        _telemetryData.lastCommandResult = parsed.lastCommandResult;
        _telemetryData.lastCommandId = parsed.lastCommandId;

        // 任务管理相关
        _telemetryData.missionCount = parsed.missionCount;
        _telemetryData.missionCurrent = parsed.missionCurrent;
        _telemetryData.missionItemReached = parsed.missionItemReached;

        // GPS2相关
        _telemetryData.gps2Latitude = parsed.gps2Latitude;
        _telemetryData.gps2Longitude = parsed.gps2Longitude;
        _telemetryData.gps2Altitude = parsed.gps2Altitude;
        _telemetryData.gps2FixType = parsed.gps2FixType;
        _telemetryData.gps2Satellites = parsed.gps2Satellites;

        // 四元数姿态
        _telemetryData.quaternionW = parsed.quaternionW;
        _telemetryData.quaternionX = parsed.quaternionX;
        _telemetryData.quaternionY = parsed.quaternionY;
        _telemetryData.quaternionZ = parsed.quaternionZ;

        // ========== 飞行日志记录 ==========
        // 仅在连接状态下记录，5Hz采样由FlightLogService内部控制
        if (_telemetryData.isConnected && _flightLogService.isRecording) {
          _flightLogService.recordEntry(_telemetryData);
        }

        // 本地位置NED
        _telemetryData.localX = parsed.localX;
        _telemetryData.localY = parsed.localY;
        _telemetryData.localZ = parsed.localZ;
        _telemetryData.localVx = parsed.localVx;
        _telemetryData.localVy = parsed.localVy;
        _telemetryData.localVz = parsed.localVz;

        // 导航控制器输出
        _telemetryData.navRoll = parsed.navRoll;
        _telemetryData.navPitch = parsed.navPitch;
        _telemetryData.navBearing = parsed.navBearing;
        _telemetryData.navTargetBearing = parsed.navTargetBearing;
        _telemetryData.navWpDist = parsed.navWpDist;
        _telemetryData.navAltError = parsed.navAltError;
        _telemetryData.navAspdError = parsed.navAspdError;
        _telemetryData.navXtrackError = parsed.navXtrackError;

        // 电源状态
        _telemetryData.powerFlags = parsed.powerFlags;
        _telemetryData.vcc = parsed.vcc;
        _telemetryData.vservo = parsed.vservo;
        _telemetryData.flags = parsed.flags;

        // 系统时间
        _telemetryData.systemTimeUnix = parsed.systemTimeUnix;
        _telemetryData.systemTimeBootMs = parsed.systemTimeBootMs;

        // IMU数据
        _telemetryData.imuXacc = parsed.imuXacc;
        _telemetryData.imuYacc = parsed.imuYacc;
        _telemetryData.imuZacc = parsed.imuZacc;
        _telemetryData.imuXgyro = parsed.imuXgyro;
        _telemetryData.imuYgyro = parsed.imuYgyro;
        _telemetryData.imuZgyro = parsed.imuZgyro;
        _telemetryData.imuXmag = parsed.imuXmag;
        _telemetryData.imuYmag = parsed.imuYmag;
        _telemetryData.imuZmag = parsed.imuZmag;

        // 距离传感器
        _telemetryData.distanceSensorDistance = parsed.distanceSensorDistance;
        _telemetryData.distanceSensorType = parsed.distanceSensorType;
        _telemetryData.distanceSensorId = parsed.distanceSensorId;
        _telemetryData.distanceSensorOrientation =
            parsed.distanceSensorOrientation;

        // 舵机输出
        _telemetryData.servoOutputs = List.from(parsed.servoOutputs);

        // 传感器状态（来自SYS_STATUS消息）
        _telemetryData.sensorsPresent = parsed.sensorsPresent;
        _telemetryData.sensorsEnabled = parsed.sensorsEnabled;
        _telemetryData.sensorsHealth = parsed.sensorsHealth;

        // 更新RC信号丢失状态（用于检测RC信号丢失）
        // 关键修复：同时考虑“RC消息超时”和“SYS_STATUS RC_RECEIVER健康位”
        _rcSignalLost = isRcSignalLost;

        // 检查系统报警（每次数据更新时检查）- 使用微任务延迟执行，避免阻塞UI更新
        Future.microtask(() {
          _checkSystemAlerts();
          _checkVoiceBroadcast(oldFlyMode, oldSpeed, oldAltitude);
        });

        // 记录关键数据变化并输出日志（主界面数据）
        // if (oldFlyMode != _telemetryData.currentFlyMode) {
        //   debugPrint('🔄 [主界面数据] 飞行模式变化: ${oldFlyMode?.toString() ?? "null"} -> ${_telemetryData.currentFlyMode?.toString() ?? "null"} (${_telemetryData.flightMode})');
        // }
        // if (oldVoltage != _telemetryData.voltageBattery) {
        //   debugPrint('🔄 [主界面数据] 电池电压变化: ${oldVoltage}mV -> ${_telemetryData.voltageBattery}mV (${(_telemetryData.voltageBattery / 1000.0).toStringAsFixed(2)}V)');
        // }
        // if (oldCurrent != _telemetryData.currentBattery) {
        //   debugPrint('🔄 [主界面数据] 电池电流变化: ${oldCurrent}cA -> ${_telemetryData.currentBattery}cA (${(_telemetryData.currentBattery / 100.0).toStringAsFixed(2)}A)');
        // }
        // if ((oldRoll - _telemetryData.roll).abs() > 0.01 || (oldPitch - _telemetryData.pitch).abs() > 0.01 || (oldYaw - _telemetryData.yaw).abs() > 0.01) {
        //   debugPrint('🔄 [主界面数据] 地平仪三轴变化: Roll=${(_telemetryData.roll * 180 / 3.14159).toStringAsFixed(2)}°, Pitch=${(_telemetryData.pitch * 180 / 3.14159).toStringAsFixed(2)}°, Yaw=${(_telemetryData.yaw * 180 / 3.14159).toStringAsFixed(2)}°');
        // }
        // if ((oldAltitude - _telemetryData.altitude).abs() > 100) {
        //   debugPrint('🔄 [主界面数据] 高度变化: ${(oldAltitude / 1000.0).toStringAsFixed(2)}m -> ${(_telemetryData.altitude / 1000.0).toStringAsFixed(2)}m');
        // }
        // if ((oldSpeed - _telemetryData.groundSpeed).abs() > 0.1) {
        //   debugPrint('🔄 [主界面数据] 地面速度变化: ${oldSpeed.toStringAsFixed(2)}m/s -> ${_telemetryData.groundSpeed.toStringAsFixed(2)}m/s (${(_telemetryData.groundSpeed * 3.6).toStringAsFixed(2)}km/h)');
        // }

        if (_isLoadingParameters) {
          if (effectiveCritical) {
            _throttledNotifyListeners(isCritical: true);
          } else {
            _throttleParamLoadNotifyListeners();
          }
        } else {
          _throttledNotifyListeners(isCritical: effectiveCritical);
        }
      });

      // 验证回调是否被正确设置
      // debugPrint('🔧 [TelemetryProvider] 验证onDataUpdated回调是否已设置: ${_mavlinkParser.adapterListener.onDataUpdated != null}');

      // 设置参数接收回调
      // 参考：AGC/android工程 MainActivity.java 第3813-3864行
      _mavlinkParser.onParameterReceived = (count, index) {
        final envelope = _mavlinkParser.adapterListener.currentEnvelope;
        if (envelope == null || !_isEnvelopeForParamReception(envelope)) {
          return;
        }
        // 更新最后一次收到参数的时间
        _lastParamReceivedTime = DateTime.now();
        _recordParamLoadEvent('param_value_messages');
        if (_paramFirstValueAt == null && _paramDownloadStartAt != null) {
          _paramFirstValueAt = _lastParamReceivedTime;
          _recordParamLoadEvent('first_param_value');
        }

        // 关键修复：验证参数总数是否合理
        // 65535是uint16_t的最大值，65536可能是溢出值，通常表示错误值或未初始化值
        // 正常的飞控参数数量通常在100-2000之间
        const int maxReasonableParamCount = 5000; // 合理的最大参数数量
        const int invalidParamCountThreshold = 65535; // uint16最大值

        // 检查不合理的值：大于5000、等于或大于65535（uint16最大值）、或等于65536（溢出值）
        if (count > maxReasonableParamCount ||
            count >= invalidParamCountThreshold ||
            count == 65536) {
          // 如果当前没有有效的参数总数，尝试基于index估算
          // 关键修复：BLE和经典蓝牙一样，都可以从PARAM_VALUE消息中获取参数总数
          // 但如果第一个消息的param_count无效，可以基于后续消息的index估算
          if (_parameterCount == 0) {
            // 如果这是第一个参数（index=0），暂时不设置，等待后续消息
            // 如果已经有参数了，基于index+1估算（假设这是最后一个参数）
            if (_parameterLoaded > 0) {
              // 基于当前index估算：如果index很大，说明参数总数至少是index+1
              final estimatedCount = index + 1;
              if (estimatedCount > _parameterCount) {
                _parameterCount = estimatedCount;
                debugPrint(
                  '📊 [参数总数] 基于index估算参数总数: $_parameterCount (index=$index)',
                );
              }
            }
          }
        } else {
          // 更新参数总数（取最大值，避免被后续消息覆盖）
          // 参考：AGC/android工程 MainActivity.java 第3822-3826行
          // 关键修复：BLE和经典蓝牙一样，都可以从PARAM_VALUE消息中提前获取参数总数
          if (count > _parameterCount) {
            // 中继/非飞控组件可能回极小的 param_count（如 param_index=65535 且 param_count=1），
            // 真实飞控全量总数至少数十个；据此结束会导致「全部参数只有1个」，一律忽略过小总数。
            if (count < _minPlausibleFullParamCount) {
              debugPrint(
                '⚠️ [参数总数] 忽略可疑过小总数 count=$count index=$index（疑似中继/外设回包，非飞控全量总数）',
              );
            } else {
              _parameterCount = count;
              debugPrint(
                '✅ [参数总数] 从PARAM_VALUE消息获取参数总数: $_parameterCount (index=$index)',
              );
            }
          }
        }

        // param_index：65535(0xFFFF) 常表示「按 param_id 请求」的回包（等价于 int16 -1），
        // 与 mavlink_adapter_listener 一致：不得当作分包错误整段 return，否则进度/完成判定异常。
        const int maxReasonableParamIndex = 5000;
        const int invalidParamIndexThreshold = 65535; // uint16 最大值 / 按名回应常见值
        final bool isByNameParamIndex =
            index >= invalidParamIndexThreshold ||
            index > maxReasonableParamIndex;

        if (!isByNameParamIndex) {
          final indexAdded = _receivedParamIndices.add(index);
          if (indexAdded) {
            _lastParamProgressTime = DateTime.now();
          }
          final observedByIndex = _receivedParamIndices.length;
          final observedByStorage = _parameters.length;
          _parameterLoaded = observedByStorage > observedByIndex
              ? observedByStorage
              : observedByIndex;

          final effectiveCount = _parameterCount > 0 && _parameterCount <= 5000
              ? _parameterCount
              : null;
          if (effectiveCount != null &&
              (_receivedParamIndices.length >= effectiveCount ||
                  _parameters.length >= effectiveCount)) {
            Future.delayed(const Duration(milliseconds: 500), () {
              if (_isLoadingParameters &&
                  (_receivedParamIndices.length >= effectiveCount ||
                      _parameters.length >= effectiveCount)) {
                _tryCompleteOrStartBleGapFill();
              }
            });
          } else if (effectiveCount == null && _parameterLoaded > 0) {
            // 总数不可靠时由 _checkParamLoadTimeout 等路径收尾
          }
        } else {
          final now = DateTime.now();
          final shouldLogByName =
              _lastByNameParamResponseLogAt == null ||
              now.difference(_lastByNameParamResponseLogAt!) >=
                  const Duration(seconds: 3);
          if (shouldLogByName) {
            _lastByNameParamResponseLogAt = now;
            if (count < 30 && index >= invalidParamIndexThreshold) {
              debugPrint(
                '📋 [参数接收] 按名回应 param_index=$index param_count=$count（参数已由存储回调写入，不计入 index 进度）',
              );
            } else {
              debugPrint(
                '📋 [参数接收] 非序号进度 param_index=$index param_count=$count（不计入 index 进度）',
              );
            }
          }
        }

        final progress = parameterLoadProgress;

        if (!isByNameParamIndex &&
            (_parameterLoaded % (_isUsbConnection ? 500 : 100) == 0 ||
                index == 0)) {
          // 参数洪峰期间减少 AlertService 触发，避免大量告警记录与监听通知占用主线程。
          if (_isUsbConnection) {
            debugPrint(
              '📋 [参数进度-USB] $_parameterLoaded个 (${(progress * 100).toStringAsFixed(1)}%)',
            );
          } else {
            _alertService.addAlert(
              6,
              '${AppText.ui('正在加载参数: ')}${_parameterLoaded}${AppText.ui('个 (')}${(progress * 100).toStringAsFixed(1)}${'%)'}',
              'SYSTEM',
            );
          }
        }

        if (_isLoadingParameters) {
          _throttleParamLoadNotifyListeners();
        } else {
          _throttledNotifyListeners(isCritical: false);
        }
        // debugPrint('✅ [参数进度] notifyListeners()调用完成，UI应已更新');
      };

      // 设置参数值接收回调（用于存储参数）
      // 参考：AGC/android工程 MainActivity.java 参数存储
      _mavlinkParser
          .adapterListener
          .onParameterValueReceived = (paramId, paramValue, paramType) {
        final envelope = _mavlinkParser.adapterListener.currentEnvelope;
        if (envelope == null || !_isEnvelopeForParamReception(envelope)) {
          return;
        }
        // 关键修复：在参数实际存储时也更新接收时间戳（用于超时检测）
        // 这确保超时机制基于实际参数接收，而不是消息计数
        final now = DateTime.now();
        _lastParamReceivedTime = now;
        _recordParamLoadEvent('param_values_stored');
        if (_paramFirstValueAt == null && _paramDownloadStartAt != null) {
          _paramFirstValueAt = now;
          _recordParamLoadEvent('first_param_value');
          final firstMs = now.difference(_paramDownloadStartAt!).inMilliseconds;
          debugPrint('⏱️ [参数性能] 首个PARAM_VALUE到达: ${firstMs}ms');
        }

        // 记录参数增长（用于检测参数是否还在接收）
        final previousCount = _parameters.length;
        _parameters[paramId] = paramValue;
        _parameterTypes[paramId] = paramType;
        if (_parameters.length > previousCount) {
          _lastParamProgressTime = now;
        }
        _noteFcScreenParamReceived(paramId);

        // 参数高频阶段减少日志量（USB 下每 500 个一次），避免调试输出拖慢下载。
        final logModulo = _isUsbConnection ? 500 : 100;
        if (_parameters.length % logModulo == 0 || _parameters.length <= 10) {
          debugPrint(
            '💾 [参数存储] 已存储参数: ${_parameters.length}个, 最新参数: $paramId=$paramValue',
          );
        }
        _logParamDownloadProgressRate();

        // 如果参数数量增加，更新增长检测（用于超时判断）
        if (_parameters.length > previousCount && _isLoadingParameters) {
          // 参数数量增加，重置检查时间，确保超时机制知道参数还在增长
          if (_lastParamCountCheckTime == null ||
              DateTime.now().difference(_lastParamCountCheckTime!).inSeconds >=
                  2) {
            _lastParamCountCheckTime = DateTime.now();
            _lastStoredParamCount = _parameters.length;
          }
        }
        if (_isLoadingParameters) {
          _throttleParamLoadNotifyListeners();
        } else {
          _throttledNotifyListeners(isCritical: false);
        }
      };

      // 辅助函数：获取严重程度文本（已关闭日志，暂时注释）
      // String getSeverityText(int severity) {
      //   switch (severity) {
      //     case 0: return 'EMERGENCY';
      //     case 1: return 'ALERT';
      //     case 2: return 'CRITICAL';
      //     case 3: return 'ERROR';
      //     case 4: return 'WARNING';
      //     case 5: return 'NOTICE';
      //     case 6: return 'INFO';
      //     case 7: return 'DEBUG';
      //     default: return 'UNKNOWN';
      //   }
      // }

      // 设置MAG_CAL_PROGRESS回调（罗盘校准进度）
      // 参考：QGC APMSensorsComponentController.cc _handleMagCalProgress
      // 参考：Mission Planner ConfigHWCompass.cs timer1_Tick方法（直接从消息结构体读取completion_pct）
      _mavlinkParser
          .onMagCalProgress = (compassId, calMask, calStatus, attempt, completionPct) {
        debugPrint('📊 [MAG_CAL_PROGRESS] ========== 收到罗盘校准进度消息 ==========');
        debugPrint(
          '📊 [MAG_CAL_PROGRESS] compassId=$compassId, calMask=$calMask, calStatus=$calStatus, attempt=$attempt, completionPct=$completionPct%',
        );
        debugPrint(
          '📊 [MAG_CAL_PROGRESS] Stream状态: isClosed=${_compassCalProgressController.isClosed}',
        );

        // 直接通过Stream广播进度消息（参考Mission Planner的做法）
        if (!_compassCalProgressController.isClosed) {
          final data = {
            'compassId': compassId,
            'calMask': calMask,
            'calStatus': calStatus,
            'attempt': attempt,
            'completionPct': completionPct,
          };
          debugPrint('📊 [MAG_CAL_PROGRESS] 通过Stream发送数据: $data');
          _compassCalProgressController.add(data);
          debugPrint('📊 [MAG_CAL_PROGRESS] Stream数据已发送');
        } else {
          debugPrint('⚠️ [MAG_CAL_PROGRESS] Stream已关闭，无法发送数据');
        }

        // 添加到AlertService，用于UI显示（保留，用于其他UI组件）
        _alertService.addAlert(
          6,
          '${AppText.ui('罗盘')}${compassId + 1}${AppText.ui('校准进度: ')}${completionPct}${'%'}',
          'MAG_CAL_PROGRESS',
        );

        // 通知UI更新
        notifyListeners();
        debugPrint('📊 [MAG_CAL_PROGRESS] ========== 处理完成 ==========');
      };

      // ArduPilot 六面加速度计校准姿态（Mission Planner ConfigAccelerometerCalibration.cs）
      _mavlinkParser.adapterListener.onAccelCalVehiclePosReceived =
          (vehiclePos) {
            if (!_accelCalVehiclePosController.isClosed) {
              _accelCalVehiclePosController.add(vehiclePos);
            }
          };

      // 设置MAG_CAL_REPORT回调（罗盘校准报告）
      // 参考：QGC APMSensorsComponentController.cc _handleMagCalReport
      // 参考：Mission Planner ConfigHWCompass.cs BUT_OBmagcalaccept_Click
      _mavlinkParser
          .onMagCalReport = (compassId, calMask, calStatus, fitness, ofsX, ofsY, ofsZ, autosaved) {
        debugPrint(
          '📊 [MAG_CAL_REPORT] 收到罗盘校准报告: compassId=$compassId, calMask=$calMask, calStatus=$calStatus, fitness=$fitness, ofs=($ofsX, $ofsY, $ofsZ), autosaved=$autosaved',
        );

        // 根据calStatus判断校准结果（严格按 MAG_CAL_STATUS 枚举）
        // 0~3=进行中, 4=MAG_CAL_SUCCESS, 5=FAILED, 6=FAILED_ORIENTATION,
        // 7=FAILED_RADIUS, 8=FAILED_OFFSETS, 9=FAILED_DIAG_SCALING, 10=FAILED_RESIDUALS_HIGH
        String statusText;
        int severity;
        final isSuccess = (calStatus == 4); // MAG_CAL_SUCCESS
        final isFailed = (calStatus >= 5); // 包含 6~10 新失败码

        if (isSuccess) {
          statusText =
              '${AppText.ui('罗盘')}${compassId + 1}${AppText.ui('校准成功 (fitness=')}${fitness.toStringAsFixed(2)}${' mgauss)'}';
          severity = 6; // INFO

          // autosaved=0 表示飞控尚未把校准结果写入参数，需要发送
          // MAV_CMD_DO_ACCEPT_MAG_CAL(42425) 确认保存后才算真正成功。
          if (autosaved == 0) {
            debugPrint(
              '⚠️ [MAG_CAL_REPORT] autosaved=0，需要发送MAV_CMD_DO_ACCEPT_MAG_CAL(42425)确认保存',
            );
            statusText += AppText.ui(' (需要确认)');
          } else {
            debugPrint('✅ [MAG_CAL_REPORT] autosaved=1，校准结果已自动保存到参数');
          }

          // 延迟请求参数列表更新（无论autosaved是0还是1）
          // 优化：添加防抖机制，避免频繁请求导致进度条闪烁
          Future.delayed(const Duration(seconds: 2), () {
            // 如果正在加载参数，跳过本次请求
            if (_isLoadingParameters) {
              debugPrint('⏸️ [MAG_CAL_REPORT] 参数加载中，跳过参数列表请求（避免进度条闪烁）');
              return;
            }

            // 防抖检查：如果最近10秒内已经请求过参数列表，跳过本次请求
            final now = DateTime.now();
            if (_lastParamRequestTime != null) {
              final timeSinceLastRequest = now.difference(
                _lastParamRequestTime!,
              );
              if (timeSinceLastRequest < _paramRequestDebounceInterval) {
                debugPrint(
                  '⏸️ [MAG_CAL_REPORT] 距离上次参数列表请求仅${timeSinceLastRequest.inSeconds}秒，跳过本次请求（防抖机制）',
                );
                return;
              }
            }

            debugPrint('📋 [MAG_CAL_REPORT] 校准完成，请求参数列表更新以检查校准参数...');
            _lastParamRequestTime = now;
            requestParameterList();
          });
        } else if (isFailed) {
          statusText =
              '${AppText.ui('罗盘')}${compassId + 1}${AppText.ui('校准失败')} (cal_status=$calStatus, fitness=${fitness.toStringAsFixed(2)} mgauss)';
          severity = 3; // ERROR
          debugPrint(
            '⚠️ [MAG_CAL_REPORT] 校准失败: cal_status=$calStatus, autosaved=$autosaved, fitness=${fitness.toStringAsFixed(2)}',
          );
          // 诊断信息：分析可能的失败原因
          debugPrint('📋 [MAG_CAL_REPORT] 校准失败诊断信息：');
          debugPrint(
            '   - fitness=${fitness.toStringAsFixed(2)} mgauss（较低的值表示更好的校准质量）',
          );
          debugPrint(
            '   - offsets: X=${ofsX.toStringAsFixed(2)}, Y=${ofsY.toStringAsFixed(2)}, Z=${ofsZ.toStringAsFixed(2)}',
          );
          debugPrint(
            '   - 可能原因：1) 电磁干扰（电机、金属物体） 2) 校准过程中移动不当 3) 数据覆盖不够完整 4) 传感器硬件问题',
          );
          debugPrint('   - 建议：远离干扰源，确保飞行器在校准过程中保持稳定，按照提示完整旋转飞行器');
        } else {
          // 其他状态值（0=未开始, 1=等待开始, 2=运行第一步, 3=运行第二步等）
          statusText =
              '${AppText.ui('罗盘')}${compassId + 1}${AppText.ui('校准状态: ')}${calStatus}${' (fitness='}${fitness.toStringAsFixed(2)}${' mgauss)'}';
          severity = 5; // NOTICE
        }

        // 添加到AlertService，并附带结构化数据供校准页按数值判断（不依赖文本子串）
        _alertService.addAlert(
          severity,
          statusText,
          'MAG_CAL_REPORT',
          compassCalReport: CompassCalReport(
            compassId: compassId,
            calMask: calMask,
            calStatus: calStatus,
            autosaved: autosaved,
            fitness: fitness,
            ofsX: ofsX,
            ofsY: ofsY,
            ofsZ: ofsZ,
          ),
        );

        // 通知UI更新
        notifyListeners();
      };

      // 设置STATUSTEXT回调（用于报警）
      // 参考：AGC/android工程 MainActivity.java 第576-592行
      // 2. 监听STATUSTEXT消息流，处理飞控的姿态提示
      // 当飞控发送STATUSTEXT消息时（如"Place vehicle level and press OK"），
      // 这个回调会被触发，用于处理6面校准的交互式流程
      _mavlinkParser
          .onStatustext = (systemId, componentId, severity, text, id, chunkSeq) {
        // 关键修复：只接受来自飞控的STATUSTEXT消息
        // 飞控通常使用systemId=1（或已识别的飞控systemId），componentId=1（或飞控的componentId）
        // 地面站使用componentId=190（MAV_COMP_ID_MISSIONPLANNER）
        final fc = resolveMavlinkAutopilotCommandTarget();
        final fcSystemId = fc.$1;
        final fcComponentId = fc.$2;
        const int gcsComponentId = 190; // 地面站组件ID (MAV_COMP_ID_MISSIONPLANNER)

        // 检查消息来源：只接受来自飞控的消息
        // 飞控消息：systemId匹配且componentId匹配（不是地面站的componentId=190）
        if (systemId != fcSystemId ||
            componentId == gcsComponentId ||
            (componentId != fcComponentId && componentId != 0)) {
          // 不是来自飞控的消息，跳过处理
          // 注意：componentId=0可能是某些飞控的特殊情况，允许通过
          if (componentId != 0) {
            debugPrint(
              '🔍 [STATUSTEXT过滤] 消息被过滤: systemId=$systemId (飞控=$fcSystemId), componentId=$componentId (飞控=$fcComponentId, 地面站=$gcsComponentId)',
            );
          }
          return;
        }

        // 处理多部分消息拼接
        // 如果id为0且chunkSeq为0，说明是单条消息，直接处理
        // 如果id不为0，说明是多部分消息，需要拼接
        if (id == 0 && chunkSeq == 0) {
          // 单条消息，直接处理
          _processStatusTextMessage(severity, text);
        } else {
          // 多部分消息，需要拼接
          _processStatusTextChunk(id, chunkSeq, severity, text);
        }
      };

      // AUTOPILOT_VERSION 解析结果写回 TelemetryData（对齐 MP：版本号与 UID）
      _mavlinkParser
          .adapterListener
          .onAutopilotVersionParsed = (main, sub, rev, type, uid) {
        final versionStr = 'V$main.$sub.$rev';
        var changed = false;
        if (_telemetryData.firmwareVersion != versionStr) {
          _telemetryData.firmwareVersion = versionStr;
          changed = true;
        }
        if (_telemetryData.firmwareName == null ||
            _telemetryData.firmwareName!.isEmpty) {
          if (!isMspProtocol) {
            _telemetryData.firmwareName = 'ArduPilot';
            changed = true;
          }
        }
        if (_telemetryData.flightControllerId == null ||
            _telemetryData.flightControllerId!.isEmpty) {
          final uidStr = uid.toRadixString(16).toUpperCase().padLeft(16, '0');
          _telemetryData.flightControllerId = uidStr;
          changed = true;
        }
        if (changed) {
          debugPrint(
            '✅ [AUTOPILOT_VERSION] 版本=$versionStr, uid=0x${uid.toRadixString(16)}',
          );
          notifyListeners();
        }
      };

      // 设置COMMAND_ACK回调
      _mavlinkParser.adapterListener.onCommandAckReceived = null;
      _mavlinkParser
          .adapterListener
          .onCommandAckEnvelope = (envelope, command, result, progress, resultParam2) {
        try {
          LatencyProbe.onAck(command);
          // 511 生效校验。COMMAND_ACK 不含 message id（MAVLink 规范如此），
          // 所以只能统计整体通过率：全被拒 = 固件不认 SET_MESSAGE_INTERVAL。
          if (command == 511) {
            _noteSetMessageIntervalAck(result);
          }
          final activeOk = _isEnvelopeForActiveTarget(envelope);
          if (!activeOk) {
            final setModeAck = command == 176 || command == 11;
            if (setModeAck && _isEnvelopeForParamReception(envelope)) {
              CrashLogService.instance.recordEvent(
                'set_mode_ack',
                'accepted_via_fc_filter command=$command result=$result '
                    'sys=${envelope.sourceSystem} comp=${envelope.sourceComponent}',
              );
            } else {
              if (setModeAck) {
                CrashLogService.instance.recordEvent(
                  'set_mode_ack_drop',
                  'command=$command result=$result '
                      'sys=${envelope.sourceSystem} comp=${envelope.sourceComponent}',
                );
              }
              return;
            }
          } else if (command == 176 || command == 11) {
            CrashLogService.instance.recordEvent(
              'set_mode_ack',
              'command=$command result=$result '
                  'sys=${envelope.sourceSystem} comp=${envelope.sourceComponent}',
            );
          }
          const resultParam1 = 0;
          if (command == 0) {
            debugPrint('⚠️ [命令确认] 忽略 command=0：禁止用时间窗口猜测事务');
            return;
          }
          // 只保留校准相关的命令确认日志
          final isCalibrationCmd = command == 241 || _pendingCommand == 241;
          if (isCalibrationCmd) {
            debugPrint(
              '📥 [命令确认接收] [CALIBRATION] ========== 收到校准命令ACK ==========',
            );
            debugPrint(
              '📥 [命令确认接收] [CALIBRATION] command=$command, result=$result',
            );
            debugPrint(
              '📥 [命令确认接收] [CALIBRATION] resultParam1=$resultParam1, resultParam2=$resultParam2',
            );
            debugPrint(
              '📥 [命令确认接收] [CALIBRATION] pendingCommand=$_pendingCommand',
            );
            debugPrint(
              '📥 [命令确认接收] [CALIBRATION] commandSentTime=$_commandSentTime',
            );
            if (_commandSentTime != null) {
              final timeSinceSent = DateTime.now().difference(
                _commandSentTime!,
              );
              debugPrint(
                '📥 [命令确认接收] [CALIBRATION] 距离命令发送时间: ${timeSinceSent.inMilliseconds}ms',
              );
            }
          }

          // 关键修复：验证command值的有效性
          // MAVLink标准命令ID范围：0-600
          // MAVLink扩展命令ID范围：2000-3000（如WINCH命令）
          // ArduPilot扩展命令ID范围：40000+（如42424=MAV_CMD_DO_START_MAG_CAL, 42425, 42426）
          // 排除明显无效的范围：600-2000之间的空白区域，以及3000-40000之间的空白区域
          if ((command > 600 && command < 2000) ||
              (command > 3000 && command < 40000)) {
            if (isCalibrationCmd) {
              debugPrint('⚠️ [命令确认] command值不在合理范围内($command)，跳过处理');
            }
            return;
          }

          // 关键修复：如果command=0（UNKNOWN），但有待处理的命令，使用待处理的命令ID
          if (command == 0 && _pendingCommand != null) {
            // debugPrint('⚠️ [命令确认] command=0（UNKNOWN），但有待处理的命令$_pendingCommand，使用待处理的命令ID');
            command = _pendingCommand!;
          } else if (command == 0 && _pendingCommand == null) {
            // 检查commandSentTime，如果是在最近5秒内发送的命令，可能是对校准命令的响应
            // 关键修复：无论result值如何，都要检查是否是校准命令
            if (_commandSentTime != null) {
              final timeSinceSent = DateTime.now().difference(
                _commandSentTime!,
              );
              if (timeSinceSent < const Duration(seconds: 5)) {
                // 尝试从历史命令中推断是否是校准命令
                // 如果最近发送过命令241，且时间在5秒内，可能是校准命令的响应
                // 这里我们会在后续的matchedCommand逻辑中处理
                // debugPrint('⚠️ [命令确认] command=0（UNKNOWN），pendingCommand=null，result=$result，'
                //     '且命令在${timeSinceSent.inMilliseconds}ms前发送，可能是对最近命令的响应');
              }
            }
          }

          String commandName = _getCommandName(command);
          String resultText = _getResultText(result);

          // 清除待确认命令和超时定时器
          bool shouldClear = false;
          int? matchedCommand;

          if (_pendingCommand != null &&
              (command == _pendingCommand ||
                  (command == 0 && _pendingCommand != null))) {
            matchedCommand = command == 0 ? _pendingCommand! : command;
            shouldClear = true;
          } else if (command == 0 &&
              _pendingCommand == null &&
              _commandSentTime != null) {
            // 关键修复：无论result值如何，都要尝试匹配校准命令
            final timeSinceSent = DateTime.now().difference(_commandSentTime!);
            if (timeSinceSent < const Duration(seconds: 5)) {
              // 如果最近发送过命令，且command=0，可能是校准命令的响应
              // 尝试匹配为校准命令（241）
              matchedCommand = 241; // 假设是校准命令
              shouldClear = true;
              debugPrint('⚠️ [命令确认] command=0，尝试匹配为校准命令241，result=$result');
            }
          }

          if (shouldClear && matchedCommand != null) {
            _pendingCommand = null;
            _commandSentTime = null;
            _commandTimeoutTimer?.cancel();
            _commandTimeoutTimer = null;

            if (command == 0) {
              command = matchedCommand;
              commandName = _getCommandName(command);
            }
          }

          if (command == 209 || matchedCommand == 209) {
            onMotorTestCommandAck?.call(result);
          }

          // 提前检查是否是校准命令（无论result值如何，都要检查）
          bool isCalibrationCommand = false;
          // 首先直接检查命令ID
          if (command == 241 ||
              matchedCommand == 241 ||
              _pendingCommand == 241) {
            isCalibrationCommand = true;
            debugPrint(
              '✅ [命令确认] [ACCEL_CAL] 识别为校准命令: command=$command, matchedCommand=$matchedCommand, pendingCommand=$_pendingCommand, result=$result',
            );
          } else if (_commandSentTime != null) {
            // 如果command=0，但最近发送过命令，检查是否是校准命令
            final timeSinceSent = DateTime.now().difference(_commandSentTime!);
            if (timeSinceSent < const Duration(seconds: 5) &&
                _pendingCommand == 241) {
              isCalibrationCommand = true;
              debugPrint(
                '✅ [命令确认] [ACCEL_CAL] 通过时间窗口识别为校准命令: timeSinceSent=${timeSinceSent.inMilliseconds}ms, result=$result',
              );
            }
          }

          // 详细日志：记录所有校准命令的COMMAND_ACK响应
          if (isCalibrationCommand) {
            debugPrint(
              '📥 [命令确认] [CALIBRATION] ========== 处理校准命令ACK ==========',
            );
            debugPrint(
              '📥 [命令确认] [CALIBRATION] command=$command, result=$result',
            );
            debugPrint(
              '📥 [命令确认] [CALIBRATION] resultText=$resultText, commandName=$commandName',
            );
            debugPrint(
              '📥 [命令确认] [CALIBRATION] matchedCommand=$matchedCommand',
            );
            debugPrint('📥 [命令确认] [CALIBRATION] 当前时间: ${DateTime.now()}');

            // 如果返回UNSUPPORTED，记录详细信息用于排查
            if (result == 3) {
              // MAV_RESULT_UNSUPPORTED
              debugPrint(
                '⚠️ [命令确认] [CALIBRATION] 命令被拒绝：UNSUPPORTED (result=3)',
              );
              debugPrint('⚠️ [命令确认] [CALIBRATION] 可能原因：');
              debugPrint('   1. 飞控固件不支持该校准类型');
              debugPrint('   2. 需要更新固件版本');
              debugPrint('   3. 命令格式或参数不正确');
              debugPrint('   4. 建议：检查飞控固件版本和校准参数');
            } else if (result == 1) {
              // MAV_RESULT_TEMPORARILY_REJECTED
              debugPrint(
                '⚠️ [命令确认] [CALIBRATION] 命令暂时被拒绝：TEMPORARILY_REJECTED (result=1)',
              );
              debugPrint('⚠️ [命令确认] [CALIBRATION] 说明：飞控暂时无法执行命令，但可能会在稍后自动处理');
              debugPrint('⚠️ [命令确认] [CALIBRATION] 建议：等待STATUSTEXT消息判断最终结果');
            } else if (result == 2) {
              // MAV_RESULT_DENIED
              debugPrint('❌ [命令确认] [CALIBRATION] 命令被拒绝：DENIED (result=2)');
              debugPrint('❌ [命令确认] [CALIBRATION] 说明：飞控明确拒绝执行该命令');
            } else if (result == 4) {
              // MAV_RESULT_FAILED
              debugPrint(
                '❌ [命令确认] [CALIBRATION] 命令执行failed: FAILED (result=4)',
              );
              debugPrint('❌ [命令确认] [CALIBRATION] 说明：命令执行过程中发生错误');
            } else if (result == 0) {
              // MAV_RESULT_ACCEPTED
              debugPrint('✅ [命令确认] [CALIBRATION] 命令被接受：ACCEPTED (result=0)');
              debugPrint('✅ [命令确认] [CALIBRATION] 说明：命令已成功发送到飞控，等待校准完成');
            } else if (result == 5) {
              // MAV_RESULT_IN_PROGRESS
              debugPrint(
                'ℹ️ [命令确认] [CALIBRATION] 命令正在执行中：IN_PROGRESS (result=5)',
              );
              debugPrint('ℹ️ [命令确认] [CALIBRATION] 说明：命令正在执行，继续等待校准完成');
              // 不添加到AlertService，继续等待
              return;
            } else {
              debugPrint('⚠️ [命令确认] [CALIBRATION] 未知结果码：result=$result');
            }

            debugPrint('📥 [命令确认] [CALIBRATION] ========== ACK处理完成 ==========');
          }

          // 关键修复：如果command=0且commandName是MAV_CMD_RESERVED_0，且没有匹配到任何命令，直接忽略
          if (command == 0 &&
              (commandName.contains('UNKNOWN') ||
                  commandName == 'MAV_CMD_RESERVED_0') &&
              matchedCommand == null &&
              _pendingCommand == null) {
            if (_commandSentTime == null) {
              // debugPrint('⚠️ [命令确认] 忽略飞控自动发送的COMMAND_ACK（command=0, MAV_CMD_RESERVED_0, 无待处理命令）');
              return;
            } else {
              final timeSinceSent = DateTime.now().difference(
                _commandSentTime!,
              );
              if (timeSinceSent >= const Duration(seconds: 5)) {
                // debugPrint('⚠️ [命令确认] 忽略飞控自动发送的COMMAND_ACK（command=0, MAV_CMD_RESERVED_0, 时间=${timeSinceSent.inSeconds}秒前）');
                return;
              } else {
                if (!isCalibrationCommand) {
                  // debugPrint('⚠️ [命令确认] 忽略飞控自动发送的COMMAND_ACK（command=0, MAV_CMD_RESERVED_0, 时间=${timeSinceSent.inSeconds}秒前，非校准命令）');
                  return;
                }
              }
            }
          }

          if (result != 0) {
            // 命令失败，显示错误信息
            // 关键修复：在errorMessage中包含命令ID和结果码，便于calibration_settings.dart解析
            final effectiveCommand = matchedCommand ?? command;
            String errorMessage =
                '${AppText.ui('命令执行失败: ')}${commandName}${' ('}${effectiveCommand}${') - '}${resultText}${' (result='}${result}${')'}';

            // 关键修复：对于校准命令，需要特殊处理
            // 检查是否是校准命令：
            // - 241=MAV_CMD_PREFLIGHT_CALIBRATION（标准罗盘校准）
            // - 424=MAV_CMD_DO_START_MAG_CAL（ArduPilot标准罗盘校准）
            // - 42424=MAV_CMD_DO_START_MAG_CAL_EXTENDED（ArduPilot扩展罗盘校准）
            bool isCalibrationCmd =
                isCalibrationCommand ||
                command == 241 ||
                command == 424 ||
                command == 42424 ||
                matchedCommand == 241 ||
                matchedCommand == 424 ||
                matchedCommand == 42424 ||
                _pendingCommand == 241 ||
                _pendingCommand == 424 ||
                _pendingCommand == 42424 ||
                commandName.contains('PREFLIGHT_CALIBRATION') ||
                commandName.contains('DO_START_MAG_CAL');

            if (isCalibrationCmd) {
              // 对于校准命令，result=1 (TEMPORARILY_REJECTED) 不应该立即判定为失败
              // result=5 (IN_PROGRESS) 表示命令正在执行，应该继续等待
              // 应该等待STATUSTEXT消息来判断真正的结果
              if (result == 1) {
                // MAV_RESULT_TEMPORARILY_REJECTED
                debugPrint(
                  '⚠️ [命令确认] 校准命令暂时被拒绝 (result=1)，等待STATUSTEXT消息: command=$effectiveCommand',
                );
                // 不添加到AlertService，等待STATUSTEXT消息
                return;
              } else if (result == 5) {
                // MAV_RESULT_IN_PROGRESS
                debugPrint(
                  'ℹ️ [命令确认] 校准命令正在执行中 (result=5)，继续等待: command=$effectiveCommand',
                );
                // 不添加到AlertService，继续等待
                return;
              }

              // 其他失败情况（result=2,3,4等），添加到AlertService，消息中包含命令ID和结果码
              _alertService.addAlert(3, errorMessage, 'COMMAND_ACK');
              debugPrint(
                '❌ [命令确认] 校准命令失败: command=$effectiveCommand, result=$result, $errorMessage',
              );
              return; // 校准命令失败后直接返回，不继续处理
            }

            // 电机测试(209)：由输出设置页处理 ACK/提示，避免与 STATUSTEXT 重复报警
            if (command == 209 ||
                matchedCommand == 209 ||
                _pendingCommand == 209) {
              return;
            }

            // 解锁/上锁命令(400)被拒时，给出更友好的排查提示（含强制上锁 21196 也被拒的情况）
            if (command == 400 || matchedCommand == 400) {
              errorMessage =
                  '${AppText.ui('飞行器拒绝了上锁/解锁命令 (')}${resultText}${')。\n\n'}' +
                  AppText.ui('若强制上锁也被拒，多为飞控端限制，建议检查：\n') +
                  AppText.ui('• 油门是否在最低位\n') +
                  AppText.ui('• 参数 BRD_SAFETYENABLE、BRD_SAFETYOPTION（硬件安全开关）\n') +
                  AppText.ui('• 遥控器杆式解锁相关参数（如 ARMING_RUDDER）\n') +
                  AppText.ui('• 在 Mission Planner 中尝试上锁，若同样失败则确认为飞控/固件问题');
            }

            // 非校准命令的防抖机制：避免重复显示相同的错误消息
            final now = DateTime.now();
            if (_lastErrorMessage == errorMessage && _lastErrorTime != null) {
              final timeSinceLastError = now.difference(_lastErrorTime!);
              if (timeSinceLastError < _errorDebounceInterval) {
                // debugPrint('⚠️ [命令确认] 跳过重复的错误消息（${_errorDebounceInterval.inSeconds}秒内已显示）: $errorMessage');
                return;
              }
            }

            _lastErrorMessage = errorMessage;
            _lastErrorTime = now;

            _alertService.addAlert(3, errorMessage, 'COMMAND_ACK');
            // debugPrint('❌ [命令确认] $errorMessage');
          } else {
            // 命令成功，显示成功提示
            String successMessage = '${AppText.ui('命令执行成功: ')}${commandName}';

            // 关键修复：如果commandName仍然是UNKNOWN(0)，且没有匹配到任何命令，但可能是校准命令，仍然添加到AlertService
            if (commandName.contains('UNKNOWN') &&
                matchedCommand == null &&
                _pendingCommand == null) {
              if (isCalibrationCommand) {
                // debugPrint('⚠️ [命令确认] UNKNOWN(0)但可能是校准命令，仍然添加到AlertService用于校准监听');
              } else {
                // debugPrint('⚠️ [命令确认] 忽略UNKNOWN(0)的成功消息（无匹配命令）');
                return;
              }
            }

            // 关键修复：避免重复显示相同的成功消息（添加防抖机制）
            final now = DateTime.now();
            if (_lastSuccessMessage == successMessage &&
                _lastSuccessTime != null) {
              final timeSinceLastSuccess = now.difference(_lastSuccessTime!);
              if (timeSinceLastSuccess < _successDebounceInterval) {
                // debugPrint('⚠️ [命令确认] 跳过重复的成功消息（${_successDebounceInterval.inSeconds}秒内已显示）: $successMessage');
                return;
              }
            }

            _lastSuccessMessage = successMessage;
            _lastSuccessTime = now;

            // 检查是否已经有相同的成功消息在AlertService中（2秒内）
            final existingAlerts = _alertService.alertHistory;
            final hasDuplicate = existingAlerts.any(
              (alert) =>
                  alert.text == successMessage &&
                  alert.source == 'COMMAND_ACK' &&
                  alert.timestamp.isAfter(
                    DateTime.now().subtract(const Duration(seconds: 2)),
                  ),
            );

            if (!hasDuplicate) {
              _alertService.addAlert(6, successMessage, 'COMMAND_ACK');
              // debugPrint('✅ [命令确认] $successMessage');

              if (onCommandSuccess != null) {
                onCommandSuccess!(successMessage);
              }
            } else {
              // debugPrint('⚠️ [命令确认] 检测到重复的成功消息，跳过显示: $successMessage');
            }
          }

          notifyListeners();
        } catch (e) {
          // debugPrint('❌ [命令确认] 处理COMMAND_ACK异常: $e');
          // debugPrint('堆栈: $stackTrace');
        }
      };
    } catch (e) {
      // 即使初始化失败也继续，避免Apply崩溃
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _replayParameterLoadIfConnectedAfterBootstrap();
    });
  }

  /// USB 已连接但 [_initialize] 跳过自动拉参时，在首帧后补跑一次连接侧效。
  void _replayParameterLoadIfConnectedAfterBootstrap() {
    if (!_connectionService.isConnected) return;
    if (isMspProtocol) return;
    if (_isDtuCloudLink || _isMavlinkRemoteGuestLink) return;
    if (_isLoadingParameters) return;
    if (_parameters.length >= _minPlausibleFullParamCount) return;

    debugPrint(
      '🔄 [bootstrap] 懒加载完成时已连接，参数仅 ${_parameters.length} 个，补跑连接侧效并拉参',
    );
    _ensureParameterCallbacksEnabled();
    final usbRecover = _isUsbConnection && _usbAutoParamRequestOnRecoverPending;
    _usbAutoParamRequestOnRecoverPending = false;
    _runMavlinkLinkInitAfterConnect(
      shouldAutoRequestUsbParams: true,
      usbAutoRecover:
          usbRecover ||
          (_isUsbConnection && (_parameters.isEmpty || _parameterCount == 0)),
    );
  }

  void _handleFtpResponseFrom(
    MavlinkAdapterListener listener,
    Uint8List payload,
  ) {
    _initFtpService();
    final service = _ftpService;
    final envelope = listener.currentEnvelope;
    if (service == null || envelope == null) {
      debugPrint('⚠️ [TelemetryProvider] 收到FTP响应但目标服务未就绪');
      return;
    }
    final systemOk = envelope.sourceSystem == service.targetSystemId;
    final componentOk =
        envelope.sourceComponent == service.targetComponentId ||
        envelope.sourceComponent == 1;
    // 主链路回包的 scope 固定是 main。已保存的次要连接 ID 不一致时不能把
    // FILE_TRANSFER_PROTOCOL 丢掉，否则 uarts.txt 永远读不到，串口页只剩占位名。
    final primaryPacket = envelope.linkScope == MavlinkLinkScope.primary;
    if (!systemOk || !componentOk) {
      if (!primaryPacket) {
        debugPrint(
          '⚠️ [TelemetryProvider] 忽略非当前载具FTP响应: '
          '${envelope.sourceSystem}/${envelope.sourceComponent} '
          'scope=${envelope.linkScope}',
        );
        return;
      }
      if (!systemOk || envelope.sourceComponent != 1) {
        debugPrint(
          '⚠️ [TelemetryProvider] 忽略非当前载具FTP响应: '
          '${envelope.sourceSystem}/${envelope.sourceComponent} '
          'scope=${envelope.linkScope}',
        );
        return;
      }
    }
    service.handleFtpResponse(payload);
  }

  /// 初始化或更新FTP服务实例（与参数/命令目标一致；目标变化时重建）
  void _initFtpService() {
    final fc = resolveMavlinkAutopilotCommandTarget();
    final sysId = fc.$1;
    final compId = fc.$2;
    if (sysId <= 0 || compId <= 0) return;

    final existing = _ftpService;
    if (existing != null &&
        existing.targetSystemId == sysId &&
        existing.targetComponentId == compId) {
      return;
    }

    _ftpService = MavlinkFtpService(_connectionService, sysId, compId);
    debugPrint(
      '✅ [TelemetryProvider] FTP服务已初始化: systemId=$sysId, componentId=$compId',
    );
  }

  void _initialize() {
    try {
      // 任务服务：从飞控下载航点，供主界面地图显示
      _missionService = MissionService(_connectionService);
      _terrainProtocolService = TerrainProtocolService(_connectionService);
      _missionService.terrainProtocolService = _terrainProtocolService;
      _mavlinkParser.inspectorService = _mavlinkInspectorService;
      _mavlinkParser.vibrationProvider = _vibrationProvider;
      _mavlinkParser.adapterListener.onHomePositionMirror = (lat, lon, alt) {
        _lastHomePositionLat = lat;
        _lastHomePositionLon = lon;
        _lastHomePositionAlt = alt;
      };
      _missionService.telemetryHomeFallback = () {
        final lat = _lastHomePositionLat;
        final lon = _lastHomePositionLon;
        if (lat == null || lon == null) return null;
        if (lat == 0.0 && lon == 0.0) return null;
        return (lat: lat, lon: lon, alt: _lastHomePositionAlt ?? 0.0);
      };
      _missionService.onMissionDownloaded =
          (
            mission, {
            double? homeLatitude,
            double? homeLongitude,
            double? homeAltitude,
          }) {
            unawaited(_applyMergedMissionDownload(mission));
          };
      connectMissionService();
      connectTerrainProtocolService();

      _connectionService.beforeDisconnect = _beforeDisconnectHook;

      // 检查初始连接状态
      final initialStatus = _connectionService.status;
      _lastConnectionStatus = initialStatus;
      // debugPrint('🔗 [初始化] 初始连接状态: $initialStatus');

      // 如果初始化时已经连接，立即订阅数据流并请求参数列表
      if (initialStatus == ConnectionStatus.connected) {
        RemoteIdOutboundService.instance.onTelemetryLinkReady(this);
        // debugPrint('🔗 [初始化] 已连接，立即订阅数据流');
        _subscribeToDataStream();
        _resetHighLatencyAutoActivateState();
        _startHighLatencyOnlyDetection();
        // 策略：除 4G 数传 / 远程协助 Guest 外（含 USB/BLE/SPP/TCP），连接后自动拉参。
        if (_isDtuCloudLink) {
          debugPrint('📡 [4G数传] 跳过初始化自动拉参，仅支持手动刷新');
        } else if (_isMavlinkRemoteGuestLink) {
          debugPrint('📡 [远程协助] 跳过初始化自动拉参，优先低延迟遥测');
        } else if (_planAutoParameterListOnConnect(
          usbAutoRecover: _isUsbConnection,
        )) {
          debugPrint('🔄 [初始化] 已连接，自动加载参数列表');
          _requestParameterListAfterHeartbeat();
        }
      } else {
        // 订阅数据流（如果已连接）
        _subscribeToDataStream();
      }

      // 优化：立即检查一次连接状态（避免等待500ms定时器）
      _checkConnectionStatusAndRequestDataStreams();

      // 定时检查连接状态，当连接建立时重新订阅数据流
      _connectionCheckTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) {
          _checkConnectionStatusAndRequestDataStreams();
        },
      );

      // 移除定时更新UI，改为纯数据驱动模式
      // 只在数据变化时通过notifyListeners()通知UI更新
      // 这样可以减少不必要的UI刷新，提高性能

      // 定时检查系统报警（如RC信号丢失）
      // 参考：AGC/android工程 MainActivity.java 第2423-2448行
      _systemAlertCheckTimer = Timer.periodic(
        const Duration(milliseconds: 1000),
        (_) {
          try {
            _checkSystemAlerts();
          } catch (e) {
            // debugPrint('系统报警检查错误: $e');
          }
        },
      );

      // 定时播报遥测状态（高度、速度、电压、电流），间隔从存储读取（用户可在语音设置中配置10-300秒）
      _scheduleNextTelemetryBroadcast();

      // 多设备：监听次要 TCP 载具列表变化，维护每连接的解析与订阅
      _connectionService.secondaryVehiclesNotifier.addListener(
        _refreshSecondarySubscriptions,
      );
      _refreshSecondarySubscriptions();
    } catch (e) {
      // debugPrint('_initialize错误: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// 阶段二：启动连接后 HEARTBEAT 统计窗口，窗口结束后按 MP 规则选主设备（不覆盖用户手动覆盖）
  void _startHeartbeatSelectionWindow() {
    _heartbeatWindowTimer?.cancel();
    _heartbeatCountForWindow.clear();
    _mavlinkParser.adapterListener.onHeartbeatSeen = (systemId, componentId) {
      final key = '${systemId}_$componentId';
      _heartbeatCountForWindow[key] = (_heartbeatCountForWindow[key] ?? 0) + 1;
      _noteAutopilotHeartbeatSeen(systemId, componentId);
    };
    _heartbeatWindowTimer = Timer(
      _heartbeatWindowDuration,
      _onHeartbeatWindowEnd,
    );
  }

  void _onHeartbeatWindowEnd() {
    _heartbeatWindowTimer = null;
    _bindPrimaryHeartbeatSeenHandler();
    // 用户已在本次连接中手动选定载具（如下拉切换）时，不覆盖其选择。
    if (hasMissionTargetOverride && _activeDisplayVehicle != null) {
      _heartbeatCountForWindow.clear();
      _flushPendingParamRequest(
        reason: 'heartbeat_window_skip_existing_target',
      );
      _ensureFullParameterListIfSparse(
        reason: 'heartbeat_window_skip_existing_target',
      );
      return;
    }
    // 诊断：打印窗口内收到的所有 (sys, comp) 及次数，便于排查 MLRS 57 是否被识别
    if (kDebugMode && _heartbeatCountForWindow.isNotEmpty) {
      final entries = _heartbeatCountForWindow.entries
          .map((e) => '${e.key}=${e.value}')
          .join(', ');
      debugPrint('📡 [HeartbeatWindow] 窗口内 HEARTBEAT 统计: $entries');
    }
    int selSys = 0, selComp = 0, bestCount = 0;
    final autopilotCandidates = <({int sys, int comp, int count})>[];
    for (final e in _heartbeatCountForWindow.entries) {
      final parts = e.key.split('_');
      if (parts.length != 2) continue;
      final sys = int.tryParse(parts[0]) ?? 0;
      final comp = int.tryParse(parts[1]) ?? 0;
      final count = e.value;
      if (comp != 1 || count < 2) continue;
      autopilotCandidates.add((sys: sys, comp: comp, count: count));
    }
    if (autopilotCandidates.isNotEmpty) {
      final nonRelay = autopilotCandidates
          .where((c) => !_relaySystemIdsForHeartbeatSelection.contains(c.sys))
          .toList();
      final pool = nonRelay.isNotEmpty ? nonRelay : autopilotCandidates;
      pool.sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        if (byCount != 0) return byCount;
        return a.sys.compareTo(b.sys);
      });
      selSys = pool.first.sys;
      selComp = pool.first.comp;
      bestCount = pool.first.count;
    }
    if (selSys == 0 && selComp == 0) {
      for (final e in _heartbeatCountForWindow.entries) {
        final parts = e.key.split('_');
        if (parts.length != 2) continue;
        final sys = int.tryParse(parts[0]) ?? 0;
        final comp = int.tryParse(parts[1]) ?? 0;
        final count = e.value;
        const mavCompIdAutopilot1 = 1;
        if (comp == mavCompIdAutopilot1 && count >= 4 && count > bestCount) {
          bestCount = count;
          selSys = sys;
          selComp = comp;
        }
      }
    }
    _heartbeatCountForWindow.clear();
    if (selSys > 0 && selComp > 0) {
      const mavCompIdAutopilot1 = 1;
      _activeDisplayVehicle = _ActiveDisplayVehicle(
        connectionId: null,
        systemId: selSys,
        componentId: mavCompIdAutopilot1,
      );
      _autopilotParamListSystemId = selSys;
      _autopilotParamListComponentId = mavCompIdAutopilot1;
      _hasReceivedHeartbeat = true;
      unawaited(
        _applyActiveDisplayVehicle().then((_) {
          if (!_connectionService.isConnected) return;
          if (!_isLoadingParameters &&
              _parameters.length < _minPlausibleFullParamCount) {
            debugPrint(
              '📋 [HeartbeatWindow] 选主后触发全量拉参 target=$selSys/$selComp',
            );
            requestParameterList(force: true);
          }
        }),
      );
      _flushPendingParamRequest(
        reason: 'heartbeat_window_selected_$selSys/$selComp',
      );
      if (kDebugMode) {
        debugPrint(
          '📡 [HeartbeatWindow] 选主设备: systemId=$selSys, componentId=$selComp (count=$bestCount)',
        );
      }
    } else {
      _flushPendingParamRequest(reason: 'heartbeat_window_no_autopilot');
    }
  }

  /// 检查连接状态并请求数据流（统一处理所有连接类型：BLE、SPP、USB、TCP）
  void _checkConnectionStatusAndRequestDataStreams() {
    try {
      if (_connectionService.isConnectionUiNotifySuppressed) {
        final currentStatus = _connectionService.status;
        if (currentStatus != _lastConnectionStatus) {
          _connectionStatusDirtyWhileSuppressed = true;
        }
        _scheduleDeferredConnectionStatusCheck();
        return;
      }
      if (_connectionStatusDirtyWhileSuppressed) {
        _connectionStatusDirtyWhileSuppressed = false;
        // 远程协助切换期间可能跳过 disconnected→connected，强制补一次状态迁移。
        _lastConnectionStatus = ConnectionStatus.disconnected;
      }
      _applyConnectionStatusAndRequestDataStreams();
    } catch (e) {
      // debugPrint('连接状态检查错误: $e');
    }
  }

  void _scheduleDeferredConnectionStatusCheck() {
    _deferredConnectionStatusTimer?.cancel();
    _deferredConnectionStatusTimer = Timer(
      const Duration(milliseconds: 48),
      () {
        if (_connectionService.isConnectionUiNotifySuppressed) {
          _scheduleDeferredConnectionStatusCheck();
          return;
        }
        _checkConnectionStatusAndRequestDataStreams();
      },
    );
  }

  void _applyConnectionStatusAndRequestDataStreams() {
    try {
      if (_connectionService.isDtuPassthroughBridgeActive &&
          _connectionService.currentType == ConnectionType.dtuCloud) {
        return;
      }
      final currentStatus = _connectionService.status;
      if (currentStatus != _lastConnectionStatus) {
        // debugPrint('🔗 [连接状态] 状态变化: $_lastConnectionStatus -> $currentStatus');
        _lastConnectionStatus = currentStatus;
        if (currentStatus == ConnectionStatus.connected) {
          AppPerformanceHints.setRemoteGuestLinkActive(
            _isLowBandwidthGuestLink,
          );
          RemoteIdOutboundService.instance.onTelemetryLinkReady(this);
          // 连接建立，立即请求数据流（不等待定时器）
          final connectStreamHz = _resolveRequestStreamHz();
          debugPrint(
            '🔄 [数据流] Connection successful，立即请求数据流（${connectStreamHz}Hz）',
          );

          // USB 快速重插等可能收不到 disconnected：先清掉上一台的 SYSID/载具/参数缓存
          _resetVehicleSessionOnConnect();

          // USB 快速重插等场景可能收不到 disconnected，上一轮「加载中」会拦住 [_requestParameterList]
          if (_isLoadingParameters &&
              _parameters.isEmpty &&
              _parameterLoaded == 0) {
            debugPrint('🔄 [参数列表] 连接建立：检测到残留加载态且无参数，重置后再拉参');
            _forceResetParameterLoadStateOnly();
          }

          // 重连时清零解锁位，避免飞控重启但连接未断开时沿用错误状态（如垂起网络参数二次重启后误显示“已解锁”且无法上锁）
          _telemetryData.baseMode = _telemetryData.baseMode & ~0x80;
          _armedDebounceValue = null;
          _armedDebounceTime = null;

          // 关键修复：连接恢复后确保参数回调已恢复（飞控重启/USB自动重连等场景）
          _ensureParameterCallbacksEnabled();

          // 重新订阅数据流
          _subscribeToDataStream();

          // USB 重插恢复标记仍保留，供 _planAutoParameterListOnConnect 做「有缓存则 probe」优化；
          // 是否自动拉参统一走下方策略（除 4G/远程协助外均自动拉）。
          final bool usbRecover =
              _isUsbConnection && _usbAutoParamRequestOnRecoverPending;
          _usbAutoParamRequestOnRecoverPending = false;
          _runMavlinkLinkInitAfterConnect(
            shouldAutoRequestUsbParams: true,
            usbAutoRecover:
                usbRecover ||
                (_isUsbConnection &&
                    (_parameters.isEmpty || _parameterCount == 0)),
          );

          if (_usesConstrainedTelemetryStream) {
            Future.delayed(const Duration(milliseconds: 350), () {
              if (_connectionService.isConnected) {
                _recoverRealtimeStreams(
                  _isDtuCloudLink ? '4g_connect_350ms' : 'ble_connect_350ms',
                );
              }
            });
            Future.delayed(const Duration(milliseconds: 1200), () {
              if (!_connectionService.isConnected) return;
              // 拉参在即（已排队/已开始）时不要再补发 20Hz 预算：
              // 一轮 21 条 511 在 BLE 上要占 4s 上行，正好把马上要发的
              // FTP Open 挤到超时。真机日志里连上后 1.6s 内发了 3 轮
              //（20+21+21），随后拉参 25s 里一个字节都没拿到。
              if (_isLoadingParameters ||
                  _pendingParamRequest != null ||
                  _heartbeatParamWaitArmed) {
                debugPrint(
                  '⏭️ [实时流恢复] 拉参已排队/进行中，跳过 '
                  '${_isDtuCloudLink ? "4g" : "ble"}_connect_1200ms 补发',
                );
                return;
              }
              _recoverRealtimeStreams(
                _isDtuCloudLink ? '4g_connect_1200ms' : 'ble_connect_1200ms',
              );
            });
          }

          // 启动主界面刷新统计（用于对比BLE接收和实际刷新）
          if (_enableMainUiStatsReport && _mainUiStatsStartTime == null) {
            _mainUiStatsStartTime = DateTime.now();
            _startMainUiStatsReport();
          }

          // 连接后由 HEARTBEAT 统计窗口自动识别真实 SYSID 并拉参（勿恢复上次连接的持久化目标）
          // 阶段二：连接后 HEARTBEAT 统计窗口，按 MP 规则选主设备（compid==1 且 ≥2 次优先，否则 ≥4 次）
          final skipMavlinkUsbSideEffects = isMspProtocol;
          if (!skipMavlinkUsbSideEffects) {
            _startHeartbeatSelectionWindow();
          } else {
            _bindPrimaryHeartbeatSeenHandler();
          }

          _resetHighLatencyAutoActivateState();
          if (!skipMavlinkUsbSideEffects) {
            _startHighLatencyOnlyDetection();
          }

          // 延迟验证数据流响应（在请求数据流后15秒检查，给飞控更多时间响应）
          if (!skipMavlinkUsbSideEffects) {
            Future.delayed(const Duration(seconds: 15), () {
              if (_connectionService.isConnected) {
                _verifyDataStreamResponse();
              }
            });
          }
          // 重置语音播报状态，以便首次连接时能播报当前飞行模式
          _voiceService.reset();
          if (!skipMavlinkUsbSideEffects) {
            _startAdaptiveRealtimeRecovery();
          }
        } else if (currentStatus == ConnectionStatus.error) {
          _stopAdaptiveRealtimeRecovery();
          if (_isUsbConnection) {
            _usbAutoParamRequestOnRecoverPending = true;
          }
        } else if (currentStatus == ConnectionStatus.disconnected) {
          AppPerformanceHints.setRemoteGuestLinkActive(false);
          _usbMavlinkInitGeneration++;
          _stopAdaptiveRealtimeRecovery();
          if (_isUsbConnection) {
            _usbAutoParamRequestOnRecoverPending = true;
          }
          RemoteIdOutboundService.instance.onTelemetryLinkClosed();
          _telemetryData.openDroneIdArmStatus = null;
          _telemetryData.openDroneIdArmError = null;
          // 导入/写第二批若异常中断，suppress 可能未复位；断开后必须允许下次自动拉参
          _suppressAutoParamRequest = false;
          _suppressLockStateUpdate = false;
          // 清除飞控航点缓存
          setMissionFromFc(null);
          clearFlightTrail();
          _lastCustomModeForAutoDownload = null;
          _lastAutoModeDownloadTime = null;
          // 清除 MAVLink 固件类型，避免“先连AP再连INAV”时残留 autopilotType=3 导致路由拒绝识别为 MSP
          _telemetryData.autopilotType = 0;
          // 断开时清空飞控型号/ID，避免换连其他品牌后仍显示上一台设备名称（概况误识别修复）
          _telemetryData.flightControllerName = null;
          _telemetryData.flightControllerId = null;
          _storageService.remove('detected_flight_controller_name');
          _storageService.remove('detected_flight_controller_id');
          // 可选：清空固件展示，避免短暂显示上一台设备的固件
          _telemetryData.firmwareName = null;
          _telemetryData.firmwareVersion = null;
          _telemetryData.firmwareBuild = null;
          _rcOutBanner = RcOutBannerModel.empty;
          // 连接断开，重置HEARTBEAT标志和待处理的参数请求
          _hasReceivedHeartbeat = false;
          _heartbeatWaitTimer?.cancel();
          _heartbeatWaitTimer = null;
          _pendingParamRequest = null;
          _heartbeatParamWaitArmed = false;
          _deferAutopilotVersionRequest = false;
          _deferMissionDownloadRequest = false;
          _videoStreamInfoRequested = false;
          _terrainProtocolService.reset();
          _vibrationProvider.reset();
          _mavlinkInspectorService.reset();
          _mavlinkInspectorService.setEnabled(false);
          // 关键修复：断开时重置参数请求防抖时间，避免“先连INAV断开再连AP”时因10秒防抖导致参数不请求
          _abortParameterLoadForDisconnect();
          _lastParamRequestTime = null;
          _autopilotParamListSystemId = 0;
          _autopilotParamListComponentId = 0;
          _paramLoadLockedSystemId = 0;
          _paramLoadLockedComponentId = 0;
          // 断开时清空参数状态，避免重连后短暂显示上一设备（如INAV）的旧参数
          _parameterCount = 0;
          _parameterLoaded = 0;
          _parameters.clear();
          _parameterTypes.clear();
          _isLoadingParameters = false;
          _paramBackgroundGapFill = false;
          _paramDownloadStartAt = null;
          _paramFirstValueAt = null;
          _paramLastRateLogAt = null;
          _paramRateSnapshotCount = 0;
          _lastParamLoadCompleteTime = null;
          _dtuFullParameterCacheReady = false;
          _clearFcScreenParamLoadState();
          _paramLoadTimeoutTimer?.cancel();
          _paramLoadTimeoutTimer = null;
          // 阶段二：取消 HEARTBEAT 选主窗口并清理
          _heartbeatWindowTimer?.cancel();
          _heartbeatWindowTimer = null;
          _heartbeatCountForWindow.clear();
          _mavlinkParser.adapterListener.onHeartbeatSeen = null;
          // 重连后由 _startHeartbeatSelectionWindow / _bindPrimaryHeartbeatSeenHandler 重新绑定
          _mavlinkParser.adapterListener.clearKnownDeviceIds();
          _activeDisplayVehicle = null;
          MavlinkNetwork.instance.clear(all: true);
          _secondaryTelemetryMeta.clear();
          unawaited(_storageService.setMissionTargetOverrides(0, 0));
          unawaited(_storageService.setDisplayVehicleConnectionId(null));
          _stopHighLatencyOnlyDetection();
          _mavlinkParser.resetLinkDetectionState();
          _hlActivateSent = false;
          // 清除解锁状态防抖，避免重连后沿用旧状态
          _armedDebounceValue = null;
          _armedDebounceTime = null;
          _lastHeartbeatReceivedTime = null;
          // 断连时清零解锁位，主界面显示“已锁定”，避免预设/重启后误显示“已解锁”
          _telemetryData.baseMode = _telemetryData.baseMode & ~0x80;
          // 连接断开，取消订阅
          // debugPrint('🔗 [连接状态] 连接已断开，取消数据订阅');
          _dataSubscription?.cancel();
          _dataSubscription = null;
          _lowLatencyParsePumpRunning = false;
          _lowLatencyPacketQueue.clear();
          _latencyDropPacketCount = 0;
          _frameDropLevel = 0;
          _mavlinkParser.frameDropLevel = 0;
          _lastLatencyDropLogAt = null;
          // 停止遥测播报定时器
          _telemetryBroadcastTimer?.cancel();
          _telemetryBroadcastTimer = null;
          // 重置语音播报状态
          _voiceService.reset();
          // 停止消息频率报告
          _stopMessageFrequencyReport();
          // 停止主界面统计报告
          _stopMainUiStatsReport();
          // 停止解析统计报告
          _mavlinkParser.stopParseStatsReport();
          notifyListeners();
        }
      }
    } catch (e) {
      // debugPrint('连接状态检查错误: $e');
    }
  }

  /// 参数导入/重启流程完成后强制清除界面上的解锁位显示。
  /// 飞控重启后首条 HEARTBEAT 可能误带 armed 位，导致界面误显示“已解锁”。
  /// 在下载网络配置、导入参数、机架预设等流程的重连完成点调用。
  void clearArmedStateForParamImport() {
    _telemetryData.baseMode = _telemetryData.baseMode & ~0x80;
    _armedDebounceValue = null;
    _armedDebounceTime = null;
    _lastHeartbeatReceivedTime = null; // 促使下一条 HEARTBEAT 被当作“首条”处理
    debugPrint('🔒 [参数导入] 已清除界面解锁位显示');
    notifyListeners();
  }

  /// 等待飞控就绪后再写参数（方案 C：避免边加载边写导致 HEARTBEAT 异常）
  /// 逻辑：1) 等待收到 HEARTBEAT（最多 heartbeatTimeout）；2) 收到后再等待 postHeartbeatDelay 供飞控完成参数加载
  /// 用于下载网络配置、参数导入等重连后写第二批参数的场景
  /// [onFirstHeartbeat] 可选，首次检测到 HEARTBEAT 时调用（方案 E：用于重连后尽早发强制上锁等）
  Future<void> waitForFcReadyAfterReconnect({
    Duration heartbeatTimeout = const Duration(seconds: 10),
    Duration postHeartbeatDelay = const Duration(seconds: 5),
    void Function()? onFirstHeartbeat,
  }) async {
    if (_hasReceivedHeartbeat) {
      debugPrint(
        '⏳ [FC就绪] 已收到 HEARTBEAT，等待 ${postHeartbeatDelay.inSeconds}s 供飞控完成参数加载',
      );
      onFirstHeartbeat?.call();
      await Future.delayed(postHeartbeatDelay);
      return;
    }
    debugPrint('⏳ [FC就绪] 等待 HEARTBEAT（最多 ${heartbeatTimeout.inSeconds}s）...');
    final completer = Completer<void>();
    Timer? pollTimer;
    Timer? timeoutTimer;
    timeoutTimer = Timer(heartbeatTimeout, () {
      if (!completer.isCompleted) {
        debugPrint('⏰ [FC就绪] 等待 HEARTBEAT 超时，继续执行');
        pollTimer?.cancel();
        completer.complete();
      }
    });
    pollTimer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (completer.isCompleted) {
        t.cancel();
        return;
      }
      if (_hasReceivedHeartbeat) {
        t.cancel();
        timeoutTimer?.cancel();
        onFirstHeartbeat?.call();
        debugPrint(
          '✅ [FC就绪] 已收到 HEARTBEAT，等待 ${postHeartbeatDelay.inSeconds}s 供飞控完成参数加载',
        );
        Future.delayed(postHeartbeatDelay, () {
          if (!completer.isCompleted) completer.complete();
        });
      }
    });
    return completer.future;
  }

  /// 等待「飞控重启」真正完成并重新就绪（根参数→重启→写第二批、二次重启等流程共用）。
  ///
  /// 不能只看 [isConnected]：
  /// - USB 转串口 / 数传 / BLE 等链路在飞控重启期间连接句柄仍然有效，
  ///   重启尚未完成就会被误判为“已重连”，第二批参数写到重启中的飞控上；
  /// - Windows USB 重启后可能保留一个 open 但已失效的串口句柄，同样
  ///   `isConnected == true` 并不代表飞控回来了。
  ///
  /// 因此这里统一调用 [ConnectionService.scheduleReconnectAfterFcReboot]
  /// （Windows USB 会主动关闭旧句柄并等待 COM 重新枚举），随后清空心跳时间戳，
  /// **只认重启后新到达的 HEARTBEAT**，收到后再等 [postHeartbeatDelay]
  /// 供飞控完成参数加载。
  ///
  /// 返回 true 表示已就绪；重连失败或等不到重启后的新心跳返回 false。
  Future<bool> waitForFcRebootAndReady({
    Duration reconnectTimeout = const Duration(seconds: 45),
    Duration heartbeatTimeout = const Duration(seconds: 15),
    Duration postHeartbeatDelay = const Duration(seconds: 5),
    bool keepAutoParamSuppressed = false,
    bool keepLockStateSuppressed = false,
    void Function()? onFirstHeartbeat,
  }) async {
    final cs = _connectionService;
    bool connected() => cs.isConnected;

    Future<bool> runReconnect(Duration timeout) async {
      try {
        return await cs
            .scheduleReconnectAfterFcReboot()
            .timeout(timeout, onTimeout: () => false);
      } catch (e) {
        debugPrint('⚠️ [FC就绪] 重启重连任务异常: $e');
        return false;
      }
    }

    void reapplySuppress() {
      // 断开清理（telemetry_provider 连接状态监听）会复位两个 suppress 标志，
      // 重连后需重新置位，避免自动全量拉参覆盖第二批 / 界面误显示已解锁。
      if (keepAutoParamSuppressed) setSuppressAutoParamRequest(true);
      if (keepLockStateSuppressed) setSuppressLockStateUpdate(true);
    }

    final reconnectStart = DateTime.now();
    final ok = await runReconnect(reconnectTimeout);
    if (!ok || !connected()) {
      debugPrint('❌ [FC就绪] 重启后重连失败或超时'
          '（${DateTime.now().difference(reconnectStart).inMilliseconds}ms）');
      return false;
    }
    reapplySuppress();

    // 丢弃重启前的心跳时间戳：下面只认重启后新到达的 HEARTBEAT。
    _lastHeartbeatReceivedTime = null;
    var hbDeadline = DateTime.now().add(heartbeatTimeout);
    var forcedReopenTried = false;
    while (true) {
      while (DateTime.now().isBefore(hbDeadline)) {
        if (!connected()) {
          debugPrint('⏳ [FC就绪] 等待心跳期间链路再次断开，重新等待重连...');
          final again = await runReconnect(const Duration(seconds: 30));
          if (!again || !connected()) {
            await Future.delayed(const Duration(milliseconds: 200));
            continue;
          }
          reapplySuppress();
          _lastHeartbeatReceivedTime = null;
          continue;
        }
        if (_lastHeartbeatReceivedTime != null) {
          debugPrint('✅ [FC就绪] 已收到重启后的 HEARTBEAT，'
              '等待 ${postHeartbeatDelay.inSeconds}s 供飞控完成参数加载');
          onFirstHeartbeat?.call();
          final settleUntil = DateTime.now().add(postHeartbeatDelay);
          while (DateTime.now().isBefore(settleUntil)) {
            if (!connected()) {
              debugPrint('⚠️ [FC就绪] 参数加载缓冲期间链路断开');
              return false;
            }
            await Future.delayed(const Duration(milliseconds: 200));
          }
          return connected();
        }
        await Future.delayed(const Duration(milliseconds: 200));
      }
      // 心跳窗口内没等到新心跳：
      // 若链路仍报“已连接”，常见于半开/失效句柄（WiFi TCP 半开、非 Windows 串口/
      // 蓝牙模块在飞控重启时不主动上报断开）：旧连接上永远等不到重启后的 HEARTBEAT。
      // 强制按保存的连接配置重连一次（内部先 disconnect 再重建，覆盖 USB/TCP/UDP/
      // BLE/SPP/4G 数传），再给一轮新心跳窗口；仍然失败才判定“自动重连未成功”。
      if (connected() && !forcedReopenTried) {
        forcedReopenTried = true;
        debugPrint('♻️ [FC就绪] 等待新 HEARTBEAT 超时但链路仍显示已连接，'
            '强制关闭旧连接并重连...');
        bool reopened = false;
        try {
          reopened = await cs
              .reconnectFromSavedSettings(
                initialDelay: Duration.zero,
                maxAttempts: 20,
                retryDelay: const Duration(seconds: 1),
              )
              .timeout(const Duration(seconds: 30), onTimeout: () => false);
        } catch (e) {
          debugPrint('⚠️ [FC就绪] 强制重连异常: $e');
        }
        if (!reopened || !connected()) {
          debugPrint('❌ [FC就绪] 强制重连失败');
          return false;
        }
        reapplySuppress();
        _lastHeartbeatReceivedTime = null;
        hbDeadline = DateTime.now().add(heartbeatTimeout);
        continue;
      }
      debugPrint(
          '⏰ [FC就绪] 等待重启后新 HEARTBEAT 超时（${heartbeatTimeout.inSeconds}s）');
      return false;
    }
  }

  void _subscribeToDataStream() {
    // 如果已有订阅，先取消
    _dataSubscription?.cancel();
    _dataSubscription = null;
    _crsfFirstFrameFlushed = false; // 允许本次连接首帧 CRSF 触发一次强制刷新

    if (!_upgradeModeListenerRegistered) {
      _connectionService.isAm32ExclusiveModeNotifier.addListener(
        _onUpgradeModeChanged,
      );
      _upgradeModeListenerRegistered = true;
    }

    // 启动性能监控定时器（每30秒打印一次性能报告）
    // 已关闭性能监控报告
    // _performanceReportTimer?.cancel();
    // _performanceReportTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
    //   if (_connectionService.isConnected) {
    //     PerformanceMonitor().printPerformanceReport();
    //   }
    // });

    // 定期重新请求数据流（每30秒）；升级期间由 _onUpgradeModeChanged 取消，仅固件升级使用链路
    _startDataStreamRefreshTimer();

    // Connection successful后，等待5秒后打印第一次性能报告（给数据一些时间积累）
    // 已关闭性能监控报告
    // Future.delayed(const Duration(seconds: 5), () {
    //   if (_connectionService.isConnected) {
    //     debugPrint('📊 [性能监控] 连接后5秒，打印首次性能报告：');
    //     PerformanceMonitor().printPerformanceReport();
    //   }
    // });

    // CRSF 等协议：已连接且 stream 可用时立即订阅，避免 100ms 内首段数据丢失导致界面不刷新
    void _doSubscribe() {
      final stream = _connectionService.dataStream;
      if (stream != null && _connectionService.isConnected) {
        _usbFirstInboundAt = null;
        _usbFirstUiUpdateLogged = false;
        // debugPrint('订阅数据流: 连接状态=${_connectionService.isConnected}');
        _dataSubscription = stream.listen(
          (data) {
            if (_connectionService.blocksMavlinkTelemetryParsing) {
              return;
            }
            if (_connectionService.isDtuPassthroughBridgeActive) {
              return;
            }
            if (data.isNotEmpty) {
              _inboundPacketCount++;
              _lastInboundPacketAt = DateTime.now();
              if (_connectionService.currentType == ConnectionType.usb &&
                  _usbFirstInboundAt == null) {
                _usbFirstInboundAt = _lastInboundPacketAt;
                if (kDebugMode) {
                  debugPrint(
                    '🧪 [USB延迟探针] stage=stream_first_inbound bytes=${data.length} protocol=${_connectionService.detectedProtocol}',
                  );
                }
              }
              _handleInboundTelemetryPacketWithLatencyPriority(data);
            } else {
              // debugPrint('⚠️ [TelemetryProvider] 收到空数据'); // 减少日志输出
            }
          },
          onError: (error) {
            // debugPrint('数据流错误: $error');
            // 发生错误时，尝试重新订阅
            Future.delayed(const Duration(seconds: 1), () {
              if (_connectionService.isConnected) {
                _subscribeToDataStream();
              }
            });
          },
          onDone: () {
            // debugPrint('数据流已关闭');
            _dataSubscription = null;
          },
          cancelOnError: false,
        );
        if (_connectionService.blocksMavlinkTelemetryParsing) {
          _dataSubscription?.pause();
        }
        // debugPrint('数据流订阅成功');
      } else {
        // 连接刚建立时 stream 可能尚未创建，短延迟后重试一次
        Future.delayed(const Duration(milliseconds: 50), _doSubscribe);
      }
    }

    _doSubscribe();
  }

  bool get _preferLatestPacketLatencyMode {
    if (_isLoadingParameters) return false;
    // FTP（uarts.txt）回包不能被“只留最新块”盖掉，否则串口名永远是占位 UARTn。
    if (MavlinkFtpTransferGuard.isActive) return false;
    // DataFlash 日志下载期间必须顺序处理全部 LOG_DATA，绝不能丢包，
    // 否则会卡在低百分比下不去（对齐 MissionPlanner 顺序写盘）。
    if (FlightLogTransferGuard.isActive) return false;
    // 视频播放时优先解析最新包，避免 MAVLink 积压阻塞 UI/解码线程。
    if (AppPerformanceHints.videoPlaybackActive) return true;
    if (_isMavlinkRemoteGuestLink) return true;
    if (_connectionService.currentType == ConnectionType.dtuCloud ||
        _connectionService.currentType == ConnectionType.dtuLocator) {
      return true;
    }
    if (_connectionService.currentType != ConnectionType.usb) return false;
    final p = _connectionService.detectedProtocol;
    return p == ProtocolType.unknown ||
        p == ProtocolType.mavlink ||
        p == ProtocolType.mavlink2;
  }

  void _handleInboundTelemetryPacketWithLatencyPriority(List<int> data) {
    if (_connectionService.isDtuPassthroughBridgeActive) return;
    // DataFlash 日志下载期间：必须处理全部 LOG_DATA（不能丢包），但绝不能在平台/UI 线程上
    // 同步解析整段洪峰，否则会饿死 Win32 消息泵/帧调度 → App「未响应」。
    // 改为时间分片队列：每累计处理若干毫秒就让出事件循环，给渲染与消息泵留时间。
    if (FlightLogTransferGuard.isActive) {
      _enqueueLogBulkInbound(data);
      return;
    }
    if (_preferLatestPacketLatencyMode) {
      _enqueueLatestTelemetryPacket(data);
      return;
    }
    try {
      _parseTelemetryPacket(data);
    } catch (e, stackTrace) {
      debugPrint('❌ [TelemetryProvider] 解析数据错误: $e');
      debugPrint('❌ [TelemetryProvider] 堆栈: $stackTrace');
    }
  }

  // 日志下载期间的入站批量处理队列（时间分片，防止 UI 线程被洪峰饿死）。
  final Queue<List<int>> _logBulkInboundQueue = Queue<List<int>>();
  bool _logBulkPumpRunning = false;

  void _enqueueLogBulkInbound(List<int> data) {
    _logBulkInboundQueue.add(data);
    if (_logBulkPumpRunning) return;
    _logBulkPumpRunning = true;
    // 用 Timer(zero) 而非 microtask 启动，确保让出事件循环（microtask 链会继续饿死渲染）。
    Timer.run(_drainLogBulkInbound);
  }

  Future<void> _drainLogBulkInbound() async {
    try {
      final sw = Stopwatch()..start();
      while (_logBulkInboundQueue.isNotEmpty) {
        final chunk = _logBulkInboundQueue.removeFirst();
        try {
          _parseTelemetryPacket(chunk);
        } catch (e, stackTrace) {
          debugPrint('❌ [TelemetryProvider] 日志批量解析错误: $e');
          debugPrint('❌ [TelemetryProvider] 堆栈: $stackTrace');
        }
        // 每累计处理约 4ms 就让出事件循环（Timer(zero)），
        // 让 Win32 消息泵 / 帧渲染得到调度，避免「未响应」。
        if (sw.elapsedMilliseconds >= 4) {
          await Future<void>.delayed(Duration.zero);
          sw.reset();
        }
      }
    } finally {
      _logBulkPumpRunning = false;
      if (_logBulkInboundQueue.isNotEmpty) {
        _logBulkPumpRunning = true;
        Timer.run(_drainLogBulkInbound);
      }
    }
  }

  void _enqueueLatestTelemetryPacket(List<int> data) {
    // 字节零丢失：全部按到达顺序入队，不再覆盖中间块。
    if (data.isNotEmpty) _lowLatencyPacketQueue.addLast(data);
    if (_lowLatencyParsePumpRunning) return;

    _lowLatencyParsePumpRunning = true;
    scheduleMicrotask(_drainLowLatencyQueue);
  }

  void _drainLowLatencyQueue() {
    try {
      // 一次 microtask 吃掉当前累积的全部字节块，按序喂解析器。
      // 积压深度驱动帧级丢弃：只丢高频遥测帧，关键帧全保留。
      while (_lowLatencyPacketQueue.isNotEmpty) {
        // level = 当前块之后还有多少块积压。最后一块（最新数据）level=0，
        // 保证用户总能看到最新一帧完整遥测，只丢弃中间的陈旧批次。
        _frameDropLevel = _lowLatencyPacketQueue.length - 1;
        _mavlinkParser.frameDropLevel = _frameDropLevel;
        final chunk = _lowLatencyPacketQueue.removeFirst();
        _parseTelemetryPacket(chunk);
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [TelemetryProvider] 低时延解析错误: $e');
      debugPrint('❌ [TelemetryProvider] 堆栈: $stackTrace');
      // 异常时清空积压队列，避免死循环重入。
      _lowLatencyPacketQueue.clear();
    } finally {
      _frameDropLevel = 0;
      _mavlinkParser.frameDropLevel = 0;
      _lowLatencyParsePumpRunning = false;
      // 解析期间又进来新包：再排一次 microtask（保序，不丢）。
      if (_lowLatencyPacketQueue.isNotEmpty) {
        _lowLatencyParsePumpRunning = true;
        scheduleMicrotask(_drainLowLatencyQueue);
      }
    }
  }

  void _parseTelemetryPacket(List<int> data) {
    // G3-3 影子评估：默认关闭，零开销；开启时只统计不派发。
    if (_enableMpStyleShadow) {
      _mpStyleShadow ??= MpStylePacketReader();
      _mpStyleShadow!.feed(data);
    }
    final parseStopwatch = kReleaseMode ? null : (Stopwatch()..start());
    final isUsbMavlink =
        _connectionService.currentType == ConnectionType.usb &&
        (_connectionService.detectedProtocol == ProtocolType.mavlink ||
            _connectionService.detectedProtocol == ProtocolType.mavlink2 ||
            _connectionService.detectedProtocol == ProtocolType.unknown);
    _mavlinkParser.setByteWiseParsingPreferred(isUsbMavlink);
    final protocol = _connectionService.detectedProtocol;
    var baselinePath = 'telemetry.${protocol.name}';
    try {
      if (protocol == ProtocolType.crsf) {
        _crsfParser.parseData(data);
        return;
      }
      if (protocol == ProtocolType.msp) {
        PerformanceMonitor().recordTelemetrySkip('protocol_msp');
        return;
      }
      if (protocol == ProtocolType.unknown) {
        if (data.length >= 2 &&
            data[0] == 0x24 &&
            (data[1] == 0x4D || data[1] == 0x58)) {
          PerformanceMonitor().recordTelemetrySkip('unknown_msp_frame');
          return;
        }
        // INAV/Betaflight 启动日志多为 ASCII 文本，勿按 MAVLink 逐字节解析（易卡 UI）
        if (_looksLikePlainTextSerialData(data)) {
          PerformanceMonitor().recordTelemetrySkip('unknown_plain_text');
          return;
        }
        baselinePath = 'telemetry.unknown.mavlink_crsf';
        PerformanceMonitor().recordDataReceived();
        PerformanceMonitor().recordParseStart();
        _mavlinkParser.parseData(data);
        _crsfParser.parseData(data, optional: true);
        return;
      }
      // 协议已定案为 MAVLink 时不再双扫 CRSF：MAVLink 字节流里偶然出现
      // 0xC8/0xEE/0xEA 会让 CRSF 状态机白吃几十字节再 CRC 失败，纯浪费。
      // 协议识别期（unknown）仍保留双解析，避免漏判 CRSF 链路。
      baselinePath = 'telemetry.${protocol.name}.mavlink';
      PerformanceMonitor().recordDataReceived();
      PerformanceMonitor().recordParseStart();
      _mavlinkParser.parseData(data);
      if (!LinkProtocolGuard.isMavlinkProtocol(protocol)) {
        _crsfParser.parseData(data, optional: true);
      }
    } finally {
      if (!kReleaseMode && parseStopwatch != null) {
        parseStopwatch.stop();
        PerformanceMonitor().recordOperationDuration(
          baselinePath,
          parseStopwatch.elapsed,
        );
      }
    }
  }

  /// 串口启动日志/CLI 输出等纯文本，跳过 MAVLink 解析以免阻塞主线程。
  bool _looksLikePlainTextSerialData(List<int> data) {
    if (data.isEmpty) return false;
    var printable = 0;
    for (final b in data) {
      final v = b & 0xFF;
      if (v == 0x0D || v == 0x0A || v == 0x09 || (v >= 0x20 && v <= 0x7E)) {
        printable++;
      }
    }
    return printable >= (data.length * 0.85).ceil();
  }

  // _updateTelemetryData方法已移除，因为UI更新现在由MavlinkAdapterListener的onDataUpdated回调触发
  // 每个消息类型（GPS、姿态、电池等）都会立即触发UI更新，完全移植自Android工程
  // 参考：MainActivity.java 每个回调都使用runOnUiThread()立即更新UI
  // 数据同步逻辑已移至setOnDataUpdatedCallback回调中（第57-120行）

  /// 检查系统报警
  /// 参考：AGC/android工程 MainActivity.java 第2416-2448行
  void _checkSystemAlerts() {
    if (!_connectionService.isConnected) {
      // 未连接时，清除系统报警（但保留STATUSTEXT报警）
      _alertService.clearSystemAlerts();
      return;
    }

    // CRSF协议：不使用MAVLink的RC_CHANNELS超时判定（避免误报“RC信号丢失”）
    // CRSF链路健康由LQ等指标体现，且不会触发onRcChannelsMessageReceived回调
    if (isCrsfProtocol) {
      return;
    }

    // 检查RC信号丢失（三种判据）：
    // 1) 超过3秒未收到RC消息：RC_CHANNELS/RC_CHANNELS_RAW（兼容常规固件）
    // 2) SYS_STATUS 中 RC_RECEIVER 健康位不健康（兼容“失联但仍持续发送RC_CHANNELS”的固件）
    // 3) STATUSTEXT 明确提示 RC/Radio failsafe（兜底：兼容不更新健康位的固件）
    // 参考：AGC/android工程 MainActivity.java 第2423-2435行
    final isRcSignalLost =
        _isRcFailsafeIndicatedNow() ||
        !RcLinkHealth.isGcsRcLinkOk(_telemetryData);

    if (isRcSignalLost) {
      if (!_rcSignalLost) {
        _rcSignalLost = true;
        _alertService.addAlert(2, AppText.ui('RC信号丢失'), 'SYSTEM'); // severity=2 (CRITICAL)
      }
      // 当RC信号丢失时，将RSSI设置为0，确保UI显示正确
      if (_telemetryData.rssi > 0) {
        _telemetryData.rssi = 0;
        _telemetryData.lq = 0;
        notifyListeners(); // 立即更新UI
      }
    } else {
      if (_rcSignalLost) {
        _rcSignalLost = false;
        // RC信号恢复，可以添加一个通知（可选）
      }
    }

    // 关键修复：不再因为RC通道数据无效就将RSSI设置为0
    // 因为RSSI可能仍然有效
    // 只有当超过3秒未收到RC_CHANNELS消息时，才认为RC信号丢失
    // 注释掉以下代码，避免误判：
    // final hasValidRcChannels = _telemetryData.rcChannels.isNotEmpty &&
    //                            _telemetryData.rcChannels.any((ch) => ch > 0);
    // if (!hasValidRcChannels && _telemetryData.rssi > 0) {
    //   _telemetryData.rssi = 0;
    //   notifyListeners(); // 立即更新UI
    // }
  }

  /// 检查语音播报（其他报警检查，飞行模式和解锁状态已在onFlyModeChanged回调中处理）
  void _checkVoiceBroadcast(
    FlyMode? oldFlyMode,
    double oldSpeed,
    double oldAltitude,
  ) {
    if (!_connectionService.isConnected) {
      return;
    }

    // 注意：飞行模式和解锁状态的播报已在onFlyModeChanged回调中处理
    // 这里只处理其他报警（速度、电压、高度）

    // 检查速度报警
    final isArmed = _telemetryData.isArmed; // 获取飞机解锁状态
    final currentSpeedKmh = _telemetryData.speedKmh;
    if (currentSpeedKmh != oldSpeed) {
      _voiceService.checkSpeedAlarm(currentSpeedKmh, isArmed);
    }

    // 检查电压报警
    _voiceService.checkVoltageAlarm(
      _telemetryData.voltage,
      isArmed,
    ); // 使用电压（单位：V）

    // 检查高度报警（使用相对高度）
    final currentAltitudeM = _telemetryData.relativeAltitudeM;
    if (currentAltitudeM != oldAltitude) {
      _voiceService.checkAltitudeAlarm(currentAltitudeM, isArmed);
    }
  }

  /// 调度下一次遥测播报（从存储读取间隔，支持用户设置的10-300秒）
  void _scheduleNextTelemetryBroadcast() {
    _telemetryBroadcastTimer?.cancel();
    if (!_connectionService.isConnected) return;
    final intervalSeconds = (_storageService.getDouble(
      'telemetry_broadcast_interval',
      30.0,
    )).clamp(10.0, 300.0).toInt();
    _telemetryBroadcastTimer = Timer(Duration(seconds: intervalSeconds), () {
      try {
        _broadcastTelemetryStatus();
      } catch (e) {
        debugPrint('❌ [遥测播报] 定时播报错误: $e');
      }
      _scheduleNextTelemetryBroadcast(); // 递归调度下一次，每次从存储读取最新间隔
    });
  }

  /// 播报遥测状态（高度、速度、电压、电流）
  /// 由定时器触发，间隔由用户设置的遥测播报间隔决定（10-300秒）
  void _broadcastTelemetryStatus() {
    if (!_connectionService.isConnected) {
      return;
    }

    // 获取当前遥测数据
    final altitudeM = _telemetryData.relativeAltitudeM; // 使用相对高度
    final speedKmh = _telemetryData.speedKmh;
    final voltage = _telemetryData.voltage;
    final current = _telemetryData.current;

    // 播报遥测状态
    _voiceService.broadcastTelemetryStatus(
      altitudeM: altitudeM,
      speedKmh: speedKmh,
      voltage: voltage,
      current: current,
    );
  }

  /// 请求参数列表
  /// 参考：AGC/android工程 MainActivity.java 第3759-3808行
  /// 请求数据流（确保飞控发送SYS_STATUS、ATTITUDE等消息）
  /// 参考：QGC和MP地面站都会在Connection successful后请求数据流
  /// 4G 数传自动模式主界面流率（UDP 模块负载敏感，默认 2Hz）。
  static const double _dtuCloudStreamHz = 2.0;

  /// 远程协助 MAVLink（:5004）经中继。旧值 4Hz 偏保守，
  /// 提到 8Hz 改善异地看机时的姿态平滑度（两跳 4G RTT 已由 TCP_NODELAY 优化）。
  static const double _remoteAssistStreamHz = 8.0;

  bool get _isMavlinkRemoteGuestLink =>
      _connectionService.currentType == ConnectionType.mavlinkRemote &&
      _connectionService.isMavlinkRemoteGuestActive;
  static const double _dtuCloudParamLoadStreamHz = 0.0;

  /// BLE / 经典蓝牙 SPP 等非 USB 遥测口主界面流率（SR1+ 与 REQUEST_DATA_STREAM）。
  static const double _constrainedLinkStreamHz = 4.0;

  /// 经典蓝牙 SPP 独立主界面流率。SPP 走串口透传（57600~921600），
  /// 4Hz 太保守——ATTITUDE 10Hz 仅 400B/s，手拨飞控却明显跟手。
  /// 注意不能改 _constrainedLinkStreamHz：那个常量还被 AET 数传 USB 共用。
  static const double _classicBtStreamHz = 10.0;

  /// 4G 数传主界面流率。旧值 2Hz（500ms 一帧）是"姿态慢"的直接主因；
  /// UDP:5001 上行 10Hz ATTITUDE 只占 400B/s，4G 完全吃得住。
  static const double _dtuCloudAttitudeHz = 8.0;


  /// 4G 数传 SR1+ 分级流率。
  /// 关键：ATTITUDE 单独提到 8Hz（姿态跟手），其余维持 2Hz 省带宽。
  /// PARAMS 从 0 改 50——项目在 BLE 侧已证实写 0 = "请求拉参也不发"，
  /// 4G 上参数页慢到分钟级就是它造成的。
  static Map<String, double> get _dtuCloudSrTieredRates => {
    'EXTRA1': _dtuCloudAttitudeHz,
    'EXTRA2': _dtuCloudStreamHz,
    'POSITION': _dtuCloudStreamHz,
    'EXT_STAT': _dtuCloudStreamHz,
    'RC_CHAN': 1.0,
    'EXTRA3': 0,
    'RAW_SENS': 0,
    'PARAMS': 50,
    'ADSB': 0,
    'RAW_CTRL': 0,
    'SERVO_OUTPUT_RAW': 0,
  };

  /// BLE / 经典蓝牙 SPP SR1+ 分级流率（主界面 4Hz）。
  /// BLE 主界面报流率。
  ///
  /// 旧值固定 4Hz：姿态/位置每 250ms 才变一次，和竞品同屏对比会明显"卡"。
  /// BLE 4.2+ 协商到 MTU≥270 时一条通知能装下整帧，10Hz 只占 ~4KB/s，
  /// 对 30KB/s 的链路毫无压力；老模块（MTU 23）仍回落到 4Hz。
  /// BLE 姿态/主界面流率。
  ///
  /// 旧值 10Hz：姿态每 100ms 才来一次，再叠加 UI 100ms 采样，
  /// 手拨飞控时能看到明显"跳帧 + 延迟"。模块实测持续吞吐约 2.2KB/s，
  /// ATTITUDE 一条 40 字节，20Hz 只占 800B/s，完全吃得下。
  double get _bleMainUiStreamHz =>
      LinkStreamBudget.defaultAttitudeHz(LinkKind.ble, _linkMtu);

  /// BLE 专用 SR 分级。
  ///
  /// `PARAMS` 旧值写 0 —— 这是个隐藏的坑：ArduPilot 的 `PARAM_VALUE` 队列
  /// 由 `SRx_PARAMS` 驱动，写 0 等于「请求了参数列表也不发」，
  /// 于是逐条回退路径慢到分钟级。改成 50：只有在 GCS 主动请求时才排空队列，
  /// 平时不会产生任何额外流量。
  Map<String, double> get _bleSrTieredRates => {
    // 实测这台模块持续吞吐只有 ~24 帧/s，而飞控按 SR 配置要发 33 帧/s，
    // 结果 ATTITUDE 被挤到只剩 5.6Hz（手拨飞控明显跟不上）。
    // 所以把非姿态流压到最低，把带宽尽量让给 ATTITUDE：
    // 电压/位置这些数字人眼 1~2Hz 就够看，姿态才是"跟手"的关键。
    'EXTRA1': _bleMainUiStreamHz, // ATTITUDE 20Hz（唯一高频）
    'EXTRA2': 2.0, // 电压/电流
    'POSITION': 2.0, // 经纬度/高度
    'EXT_STAT': 1.0, // 卫星数/HDOP
    'RC_CHAN': 0,
    'EXTRA3': 0,
    'RAW_SENS': 0,
    'PARAMS': 50,
    'ADSB': 0,
    'RAW_CTRL': 0,
    'SERVO_OUTPUT_RAW': 0,
  };

  /// 非 USB 遥测口（SR1+）主界面相关流率。
  static const double _nonUsbMainUiStreamHz = 2.0;

  /// 非 USB 遥测口次要流率（RC 等）。
  static const double _nonUsbSecondaryStreamHz = 1.0;

  /// SR0 为 USB/首个 MAVLink 通道，跳过；SR1+ 按此表写入飞控。
  static const Map<String, double> _nonUsbSrTieredRates = {
    'EXTRA1': _nonUsbMainUiStreamHz,
    'EXTRA2': _nonUsbMainUiStreamHz,
    'POSITION': _nonUsbMainUiStreamHz,
    'EXT_STAT': _nonUsbMainUiStreamHz,
    'RC_CHAN': _nonUsbSecondaryStreamHz,
    'EXTRA3': 0,
    'RAW_SENS': 0,
    'PARAMS': 0,
    'ADSB': 0,
    'RAW_CTRL': 0,
    'SERVO_OUTPUT_RAW': 0,
  };

  bool get _isDtuCloudLink =>
      _connectionService.currentType == ConnectionType.dtuCloud;

  // 用链路类型而不是 _isBleConnection：连接回调瞬间 isClassicBluetooth 可能
  // 还没稳定，会让这个开关短暂为 false，于是「飞控设置」入口放弃按页分支、
  // 落到全量 requestParameterList，把 12KB 整包又拉一遍。
  bool get _usesFcScreenManifestParams =>
      _isDtuCloudLink ||
      _connectionService.currentType == ConnectionType.bluetooth;

  /// 经典蓝牙 SPP 链路（如 WYNH-MLRS-SPP）多为 MLRS/低带宽数传桥接，
  /// 无法承载 50Hz ATTITUDE，否则飞控报 "REQUESTED RATE FOR MESSAGE ID 30 TOO FAST"。
  /// 之前这类链路落到 50Hz "USB/Wired" 分支，这里纳入受限链路，统一走低频路径。
  /// 注意：USB 不按波特率自动降频（默认波特率 57600，会误伤直连飞控的常见场景），
  /// MLRS-over-USB 由用户在「遥测速率」设置里手动调低。
  bool get _isClassicBtTelemetryLink =>
      _connectionService.currentType == ConnectionType.bluetooth &&
      _connectionService.isClassicBluetooth;

  bool get _usesConstrainedTelemetryStream =>
      _isDtuCloudLink ||
      _isBleConnection ||
      _isClassicBtTelemetryLink ||
      _connectionService.isLikelyAetDatalinkUsb;

  /// 受限链路自动模式下的目标流率。
  /// 4G 8Hz / BLE 20Hz(MTU≥270) / SPP 10Hz / 其它受限口 4Hz。
  double get _effectiveConstrainedStreamHz {
    if (_isDtuCloudLink) return _dtuCloudAttitudeHz;
    if (_isBleConnection) return _bleMainUiStreamHz;
    if (_isClassicBtTelemetryLink) return _classicBtStreamHz;
    return _constrainedLinkStreamHz;
  }

  /// 用户在「遥测速率」设置里手动选择的全局主数据流目标频率（Hz）。
  /// 0 = 自动（按链路默认）。>0 时所有链路统一使用该频率，并停止 50Hz 三连发，
  /// 用于 MLRS/低带宽数传等场景（对齐 Mission Planner 可手动调速率）。
  int get _userTelemetryStreamHz {
    if (!_storageService.isInitialized) return 0;
    final v = _storageService.getInt(
      StorageService.telemetryStreamRateHzKey,
      0,
    );
    if (v <= 0) return 0;
    return v.clamp(1, 50);
  }

  /// 是否处于「用户手动限速」状态（指定了 <50Hz 的全局速率）。
  bool get _isUserLimitedStreamRate {
    final hz = _userTelemetryStreamHz;
    return hz > 0 && hz < 50;
  }

  bool get _isLowBandwidthGuestLink =>
      _usesConstrainedTelemetryStream || _isMavlinkRemoteGuestLink;

  bool get _isUsbLink => _connectionService.currentType == ConnectionType.usb;

  /// 慢速串口：USB 转串口的第三方数传、慢速 USB CDC 直连。
  ///
  /// `ConnectionType.usb` 这个名字会骗人：它包含两种完全不同的链路 ——
  /// USB CDC 直连飞控（带宽充足）和 USB 转串口接 900M 数传（57600 只有
  /// ~50 帧/s）。旧实现不区分，一律按「USB 直连」发
  /// `REQUEST_DATA_STREAM(ALL, 50)`，ArduPilot 会把每个 SR 组都重置成
  /// 50Hz，RAW_SENS 一组十几条消息直接打出几百帧/s，链路瞬间饱和：
  /// 姿态延迟 9~10 秒、MAVFTP 抢不到带宽在 26s 预算内拉不完 13KB 参数包，
  /// 回退逐条后 54 秒才读到 16%（2026-12-01 现场视频实证）。
  ///
  /// 判定顺序（详见 [UsbPortClassifier]）：
  /// 1. PnP 元数据确认是 **原生 CDC** → 高速，50Hz，不进慢速分支；
  /// 2. 确认是 **USB-UART 桥**（CP210x/CH340/FTDI/PL2303）→ 一律按数传
  ///    低速处理。桥后面接的是飞控 UART 还是 900M 电台，USB 侧看不出来，
  ///    按最窄假设走；
  /// 3. **未知**（元数据还没回来 / 是虚拟串口）→ 按波特率保守处理：
  ///    ≤115200 或拿不到波特率都算慢速。猜 20Hz 最多是"不够跟手"，
  ///    猜 50Hz 会把 57600 数传直接灌死。
  bool get _isSlowSerialLink {
    if (_connectionService.currentType != ConnectionType.usb) return false;
    switch (_connectionService.usbPortKind) {
      case UsbPortKind.nativeCdc:
        return false;
      case UsbPortKind.uartBridge:
        return true;
      case UsbPortKind.unknown:
        final baud = _connectionService.currentUsbBaudrate;
        return baud == null || LinkStreamBudget.isSlowSerialBaud(baud);
    }
  }

  /// 慢速串口的目标姿态频率。
  ///
  /// 20Hz 在 57600 上只占 ~800B/s（链路容量 ~5.7KB/s），给 MAVFTP 留足
  /// 余量；自动降档会把这里调低（见 [_startAdaptiveRealtimeRecovery]）。
  double _slowSerialAttitudeHz = 20.0;
  static const List<double> _slowSerialAttitudeSteps = [20, 12, 8, 6];

  int _resolveRequestStreamHz() {
    // 用户手动设置的全局速率优先于所有自动判定（对齐 MP 可调速率）。
    final userHz = _userTelemetryStreamHz;
    if (userHz > 0) {
      if (_lastRequestedStreamHzForLog != userHz) {
        _lastRequestedStreamHzForLog = userHz;
        debugPrint('📡 [数据流] 用户手动设置请求频率=${userHz}Hz');
      }
      return userHz;
    }
    if (_usesConstrainedTelemetryStream) {
      final hz = _effectiveConstrainedStreamHz.toInt();
      if (_lastRequestedStreamHzForLog != hz) {
        _lastRequestedStreamHzForLog = hz;
        final link = _isDtuCloudLink ? '4G数传' : 'BLE';
        debugPrint('📡 [数据流] $link链路，请求频率=${hz}Hz');
      }
      return hz;
    }
    if (_isMavlinkRemoteGuestLink) {
      final hz = _remoteAssistStreamHz.toInt();
      if (_lastRequestedStreamHzForLog != hz) {
        _lastRequestedStreamHzForLog = hz;
        debugPrint('📡 [数据流] 远程协助 MAVLink，请求频率=${hz}Hz');
      }
      return hz;
    }
    final isBle =
        _connectionService.currentType == ConnectionType.bluetooth &&
        !_connectionService.isClassicBluetooth;
    final hz = AppPerformanceHints.requestDataStreamHzFor(isBle: isBle)
        .clamp(1, 50);
    if (_lastRequestedStreamHzForLog != hz) {
      _lastRequestedStreamHzForLog = hz;
      debugPrint(
        '📡 [数据流] 当前请求频率=${hz}Hz (link=${isBle ? "BLE" : "USB/Wired"})',
      );
    }
    return hz.toInt();
  }

  /// 低带宽 Guest 链路（4G/远程协助）仅请求地图/HUD 所需流，避免 ALL/RAW 等多流占满带宽。
  void _requestGuestLinkDataStreams({
    required int targetSystem,
    required int targetComponent,
    required int streamHz,
    bool fireAndForget = false,
  }) {
    void request(int streamId) {
      final future = MavlinkCommandBuilder.requestDataStream(
        _connectionService,
        targetSystem,
        targetComponent,
        streamId,
        streamHz,
        1,
      );
      if (!fireAndForget) {
        future.catchError((_) => false);
      }
    }

    // EXTRA1: ATTITUDE；POSITION: GPS
    request(2);
    request(6);
  }

  void _requestDataStreams() {
    if (!_connectionService.isConnected) {
      debugPrint('⚠️ [数据流] 未连接，无法请求数据流');
      return;
    }

    if (!_shouldRequestMavlinkStreams) return;

    // ★ 2026-11-30 实测定位：BLE 链路下绝不能发 REQUEST_DATA_STREAM。
    //
    // MAV_DATA_STREAM_ALL(0) 会让 ArduPilot 把所有流的 SR 参数重置成同一个
    // 速率，并触发 `stream_rates_changed()` → 按 SR 参数重算每条消息的
    // interval，把 511(MAV_CMD_SET_MESSAGE_INTERVAL) 设好的精细配置全部冲掉。
    //
    // 真机证据（AET-405A-ble / ArduPlane 4.6.1）：连接稳定后 BLE 侧共收到
    // 22 类消息、总计 94.5Hz，每一类都是 5~6Hz（完全均匀），而 ATTITUDE 只有
    // 5.8Hz、帧间隔 p95=445ms、69% 的时间落在 >200ms 的空洞里 —— 就是用户
    // 看到的「一卡一卡 + 延迟约 1 秒」。
    //
    // 更关键：本机飞控只有 SR0_/SR1_ 两组 SR 参数，而 BLE 模块接的是
    // SERIAL6(UART6, MAVLink2, 115200) —— 它根本没有对应的 SR 参数可调。
    // 也就是说这条链路唯一可用的流控手段就是 511，一旦被覆盖就只能吃默认值。
    //
    // 2026-11-30 扩展：SPP / 4G 同样纳入。它们以前走 REQUEST_DATA_STREAM
    // 的分组请求（EXTRA1/POSITION），表面能用，但杂项消息一条都没关掉 ——
    // 4G 信号一差就会复现 BLE 的症状。TCP/UDP 和 USB 带宽充裕，保持原样。
    //
    // ★ 2026-12-04：USB 链路也纳入「不发 REQUEST_DATA_STREAM」。
    //
    // 原先只有 BLE/SPP/4G 和慢速串口被保护，USB 直连仍会发 ALL=50。
    // 但 ArduPlane 覆盖了 `persist_streamrates()` 返回 true
    // （ArduPlane/GCS_MAVLink_Plane.h:37，基类 GCS.h:571 是 false），
    // 于是 `handle_request_data_stream()` 里走的是
    // `streamRates[i].set_and_save_ifchanged(freq)` —— **直接写 EEPROM**。
    //
    // 后果（2026-12-04 李闯现场复现）：客户把 SR1_RAW_SENS 改成 10，
    // 参数页确认已生效，最多 30 秒内本文件的定时器又把 ALL 刷成 50，
    // EEPROM 跟着变 50；点重启从 EEPROM 读，还是 50。看起来像"设置不生效"，
    // 实际是设完立刻被我们自己改回去。Mission Planner 不做这种周期性
    // ALL 覆盖，所以同一个参数在 MP 里改得好好的。
    //
    // USB 带宽充裕，用 511 逐条设定同样够用，且不会碰 SR 参数。
    final linkKind = _linkKind;
    if (linkKind == LinkKind.ble ||
        linkKind == LinkKind.spp ||
        linkKind == LinkKind.dtuCloud ||
        linkKind == LinkKind.usb) {
      final budget = _resolveStreamBudget();
      final label = _isSlowSerialLink ? '慢速串口' : budget.label;
      debugPrint('⏭️ [数据流] $label 跳过 REQUEST_DATA_STREAM'
          '（会覆盖 SR 参数并写入 EEPROM），改走 SET_MESSAGE_INTERVAL '
          '（ATTITUDE ${budget.attitudeHz.toStringAsFixed(0)}Hz）');
      _applyStreamBudget(force: true);
      return;
    }
    final int targetSystem;
    final int targetComponent;
    if (!_hasReceivedHeartbeat) {
      targetSystem = 0;
      targetComponent = 0;
    } else {
      final fc = resolveMavlinkAutopilotCommandTarget();
      targetSystem = fc.$1;
      targetComponent = fc.$2;
    }

    // debugPrint('📡 [数据流] 开始请求数据流: systemId=$targetSystem, componentId=$targetComponent');

    // MAV_DATA_STREAM常量值（根据MAVLink协议定义）
    // MAV_DATA_STREAM_ALL = 0 (请求所有数据流)
    // MAV_DATA_STREAM_RAW_SENSORS = 1 (包含SYS_STATUS、BATTERY_STATUS等)
    // MAV_DATA_STREAM_EXTRA1 = 2 (包含ATTITUDE等)
    // MAV_DATA_STREAM_POSITION = 6 (包含GPS等)
    // MAV_DATA_STREAM_RC_CHANNELS = 7 (包含RC通道)

    // 优化：为不同数据流设置不同频率，避免数据丢失
    // - 姿态数据（ATTITUDE）：50Hz（快速变化，需要高频率）
    // - RC通道：50Hz（快速变化，需要高频率）
    // - GPS/位置数据：50Hz（提高频率以确保底部状态栏实时显示）
    // - 系统状态/电池：50Hz（提高频率以确保实时显示）
    // 参考：Mission Planner和QGC通常使用50Hz用于关键数据流
    // 关键优化：移除500ms延迟，立即请求数据流以提升BLE刷新速度
    final streamHz = _resolveRequestStreamHz();

    if (_isLowBandwidthGuestLink) {
      _requestGuestLinkDataStreams(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        streamHz: streamHz,
        fireAndForget: true,
      );
      return;
    }

    // 首先尝试请求所有数据流（MAV_DATA_STREAM_ALL = 0），确保覆盖所有可能的数据源
    // 某些飞控可能不支持单独的数据流请求，但支持ALL数据流
    MavlinkCommandBuilder.requestDataStream(
          _connectionService,
          targetSystem,
          targetComponent,
          0, // streamId: 0 = MAV_DATA_STREAM_ALL (请求所有数据流)
          streamHz,
          1, // startStop: 1 = 开始
        )
        .then((result) {
          // 已关闭数据流日志输出
          // if (result) {
          //   debugPrint('✅ [数据流] 已发送REQUEST_DATA_STREAM命令（ALL, 50Hz）');
          // } else {
          //   debugPrint('⚠️ [数据流] REQUEST_DATA_STREAM命令发送失败（ALL, 50Hz）');
          // }
        })
        .catchError((error) {
          // debugPrint('❌ [数据流] REQUEST_DATA_STREAM命令异常（ALL）: $error');
        });

    // 立即请求关键数据流（ATTITUDE等），频率设为50Hz
    // 重要：这是地平仪数据的主要来源，必须确保高频率
    MavlinkCommandBuilder.requestDataStream(
          _connectionService,
          targetSystem,
          targetComponent,
          2, // streamId: 2 = MAV_DATA_STREAM_EXTRA1 (包含ATTITUDE等)
          streamHz,
          1, // startStop: 1 = 开始
        )
        .then((result) {
          // 已关闭数据流日志输出
          // if (result) {
          //   debugPrint('✅ [数据流] 已发送REQUEST_DATA_STREAM命令（EXTRA1/ATTITUDE, 50Hz）');
          // } else {
          //   debugPrint('⚠️ [数据流] REQUEST_DATA_STREAM命令发送失败（EXTRA1/ATTITUDE, 50Hz）');
          // }
        })
        .catchError((error) {
          // debugPrint('❌ [数据流] REQUEST_DATA_STREAM命令异常（EXTRA1）: $error');
        });

    // 请求RC通道数据流，频率设为50Hz
    MavlinkCommandBuilder.requestDataStream(
          _connectionService,
          targetSystem,
          targetComponent,
          7, // streamId: 7 = MAV_DATA_STREAM_RC_CHANNELS
          streamHz,
          1, // startStop: 1 = 开始
        )
        .then((result) {
          // 已关闭数据流日志输出
          // if (result) {
          //   debugPrint('✅ [数据流] 已发送REQUEST_DATA_STREAM命令（RC_CHANNELS, 50Hz）');
          // }
        })
        .catchError((error) {
          // debugPrint('❌ [数据流] REQUEST_DATA_STREAM命令异常: $error');
        });

    // 请求位置数据流（GPS等），频率设为50Hz（提高频率以确保底部状态栏实时显示）
    MavlinkCommandBuilder.requestDataStream(
          _connectionService,
          targetSystem,
          targetComponent,
          6, // streamId: 6 = MAV_DATA_STREAM_POSITION (包含GPS等)
          streamHz,
          1, // startStop: 1 = 开始
        )
        .then((result) {
          // 已关闭数据流日志输出
          // if (result) {
          //   debugPrint('✅ [数据流] 已发送REQUEST_DATA_STREAM命令（POSITION/GPS, 50Hz）');
          // }
        })
        .catchError((error) {
          // debugPrint('❌ [数据流] REQUEST_DATA_STREAM命令异常: $error');
        });

    // 请求系统状态数据流（SYS_STATUS、BATTERY等），频率设为50Hz（提高频率以确保实时显示）
    MavlinkCommandBuilder.requestDataStream(
          _connectionService,
          targetSystem,
          targetComponent,
          1, // streamId: 1 = MAV_DATA_STREAM_RAW_SENSORS（包含 SYS_STATUS、BATTERY_STATUS 等）
          streamHz,
          1, // startStop: 1 = 开始
        )
        .then((result) {
          // 已关闭数据流日志输出
          // if (result) {
          //   debugPrint('✅ [数据流] 已发送REQUEST_DATA_STREAM命令（RAW_SENSORS/SYS_STATUS, 50Hz）');
          // }
        })
        .catchError((error) {
          // debugPrint('❌ [数据流] REQUEST_DATA_STREAM命令异常: $error');
        });
  }

  /// 立即请求数据流（无延迟版本，用于参数加载期间确保地平仪流畅刷新）
  /// 对于SPP、串口、TCP、UDP连接，在参数加载期间需要立即请求数据流，避免延迟导致的地平仪不刷新
  void _requestDataStreamsImmediately() {
    if (!_connectionService.isConnected) {
      debugPrint('⚠️ [数据流] 未连接，无法请求数据流');
      return;
    }

    if (!_shouldRequestMavlinkStreams) return;

    // 受限链路与 USB 一律不走 REQUEST_DATA_STREAM：它会把飞控所有流重算成
    // 同一速率并覆盖 511 配置；ArduPlane 更狠，直接把这组速率写进 EEPROM
    // （persist_streamrates()=true），连重启都改不回来（2026-12-04 李闯现场）。
    // 这个函数是收到 HEARTBEAT 后的首选入口，之前只在 _requestDataStreams
    // 里加了保护、漏了这里 —— 每次连上仍会发一次 ALL(0)，把刚配好的预算冲掉。
    // 慢速串口同理（2026-12-01）：57600 数传上 ALL=50 一来就堵死。
    final linkKind = _linkKind;
    if (linkKind == LinkKind.ble ||
        linkKind == LinkKind.spp ||
        linkKind == LinkKind.dtuCloud ||
        linkKind == LinkKind.usb) {
      _applyStreamBudget(force: true);
      return;
    }

    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;
    final streamHz = _resolveRequestStreamHz();

    if (_isLowBandwidthGuestLink) {
      _requestGuestLinkDataStreams(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        streamHz: streamHz,
      );
      return;
    }

    // 立即请求所有数据流（MAV_DATA_STREAM_ALL = 0），确保覆盖所有可能的数据源
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      0, // streamId: 0 = MAV_DATA_STREAM_ALL (请求所有数据流)
      streamHz,
      1, // startStop: 1 = 开始
    );

    // 立即请求关键数据流（ATTITUDE等），频率设为50Hz
    // 重要：这是地平仪数据的主要来源，必须确保高频率
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      2, // streamId: 2 = MAV_DATA_STREAM_EXTRA1 (包含ATTITUDE等)
      streamHz,
      1, // startStop: 1 = 开始
    );

    // 请求RC通道数据流（RC_CHANNELS），频率设为50Hz
    // 关键：用于顶部状态栏显示RC RSSI/LQ，以及“RC信号丢失”检测
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      7, // streamId: 7 = MAV_DATA_STREAM_RC_CHANNELS
      streamHz,
      1, // startStop: 1 = 开始
    );

    // 请求位置数据流（GPS等），频率设为50Hz
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      6, // streamId: 6 = MAV_DATA_STREAM_POSITION (包含GPS等)
      streamHz,
      1, // startStop: 1 = 开始
    );

    // 请求系统状态数据流（SYS_STATUS、BATTERY等），频率设为50Hz
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      1, // streamId: 1 = MAV_DATA_STREAM_RAW_SENSORS (包含SYS_STATUS、BATTERY_STATUS等)
      streamHz,
      1, // startStop: 1 = 开始
    );
  }

  /// 按指定频率请求数据流（用于参数加载期间限频，释放带宽给 PARAM_VALUE）
  void _requestDataStreamsAtHz(int rateHz) {
    if (!_connectionService.isConnected) {
      debugPrint('⚠️ [数据流] 未连接，无法请求数据流（限频模式）');
      return;
    }
    if (!_shouldRequestMavlinkStreams) return;
    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;
    final boundedRateHz = rateHz.clamp(1, 50).toInt();
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      0,
      boundedRateHz,
      1,
    );
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      2,
      boundedRateHz,
      1,
    );
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      7,
      boundedRateHz,
      1,
    );
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      6,
      boundedRateHz,
      1,
    );
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      targetSystem,
      targetComponent,
      1,
      boundedRateHz,
      1,
    );
  }

  /// 拉参期间暂停遥测，为 PARAM_VALUE 让出链路带宽。
  void _requestDataStreamsStop() {
    if (!_connectionService.isConnected || !_shouldRequestMavlinkStreams)
      return;

    final kind = _linkKind;
    if (kind == LinkKind.ble ||
        kind == LinkKind.spp ||
        kind == LinkKind.dtuCloud ||
        kind == LinkKind.usb) {
      // 受限链路与 USB 绝不能发 REQUEST_DATA_STREAM(0)：它会重置所有 SR 参数、
      // 重算每条消息 interval，把 511 配置整体冲掉；而且拉参结束还得
      // 重新下发一遍，白白多一轮握手。改用"极简预算"——只留
      // HEARTBEAT/SYS_STATUS/ATTITUDE 各 1Hz，带宽照样让给 FTP。
      //
      // USB 尤其不能再发：这里传的是 rate=0，ArduPlane 的
      // persist_streamrates()=true 会把 **SRx_* 全部存成 0** 写进 EEPROM，
      // 拉参结束后用户自己的 SR 配置就永久丢了（2026-12-04）。
      _applyStreamBudget(force: true, paramLoading: true);
      return;
    }

    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;
    for (final streamId in [0, 1, 2, 6, 7]) {
      MavlinkCommandBuilder.requestDataStream(
        _connectionService,
        targetSystem,
        targetComponent,
        streamId,
        0,
        0,
      );
    }
  }

  /// 请求数据流（参数加载期间将关键数据流降低到10Hz，非关键数据流停止）
  /// 对齐 MP：仅 BLE 在拉参期降速；USB 保持正常流率，避免额外流程干扰。
  void _requestDataStreamsForParamLoading() {
    if (!_connectionService.isConnected) {
      debugPrint('⚠️ [数据流] 未连接，无法请求数据流（参数加载模式）');
      return;
    }
    // MP 风格：弱链路拉参阶段统一只保留 4Hz 必要遥测。
    final isBleConnection =
        _connectionService.currentType == ConnectionType.bluetooth &&
        !_connectionService.isClassicBluetooth;
    final isUsbConnection =
        _connectionService.currentType == ConnectionType.usb;
    if (isBleConnection || _isClassicBtTelemetryLink || _isDtuCloudLink) {
      // 必须全停。实测这台 AET-405A-ble（模块吞吐 ~1.2KB/s）：
      // 留 2Hz 遥测时 burst 每轮只推进 ~1.3KB 就丢包/静默，7 轮才凑够 12KB；
      // 而且丢出来的洞还得整轮重发。参数包只有 12KB，停 10 秒遥测换来
      // 一次成功，远比"界面数字在跳但参数反复失败"划算。
      // 2026-11-27 曾试过拉参期保留 5Hz 姿态，实测拉参和姿态互相抢带宽，
      // 拉参后稳态也从 10~12Hz 掉到 4~8Hz，已回退。
      //
      // 2026-11-30：上限从"全停"改为极简预算（心跳/系统状态/姿态各 1Hz）。
      // 受限链路上 REQUEST_DATA_STREAM(0) 会冲掉 511 配置，改用 511 下发，
      // 流量代价只有 ~120B/s，但拉参结束后不必再重配一轮。
      debugPrint(
        '📡 [数据流-参数加载] ${_resolveStreamBudget().label}：'
        '降到极简遥测，独占带宽给 FTP',
      );
      _requestDataStreamsStop();
    } else if (isUsbConnection) {
      final baud = _connectionService.currentUsbBaudrate;
      // 注释说"USB 保持正常流率"，旧实现却降到 4Hz + UI 100ms 节流，
      // 导致每次 USB 连接头几秒姿态必然卡（250ms/帧 + 10fps 显示）。
      // 按波特率分流：高速 USB 带宽充足无需降；慢速串口必须让路给 MAVFTP。
      if (baud != null && baud >= 460800 && !_isSlowSerialLink) {
        debugPrint('📡 [数据流-参数加载] USB($baud)：高速口，拉参期保持正常流率');
        _requestDataStreams();
      } else if (_isSlowSerialLink) {
        // 关键修复（2026-12-01 现场实证）：57600 数传上留 20Hz 全流，
        // MAVFTP 在 26s 预算内连一个字节都抢不到，直接回退逐条读取 ——
        // 1099 个参数跑到 54s 才 16%。这里改成 511 极简预算（心跳/
        // 系统状态/姿态各 1Hz，约 120B/s），把 95% 带宽让给 FTP。
        debugPrint(
          '📡 [数据流-参数加载] 慢速串口(${baud ?? "未知"})：'
          '降到极简遥测（1Hz），独占带宽给 MAVFTP',
        );
        _requestDataStreamsStop();
      } else {
        debugPrint(
          '📡 [数据流-参数加载] USB(${baud ?? "未知"})：降到 20Hz（原 4Hz）',
        );
        _requestDataStreamsAtHz(20);
      }
    } else if (_isDtuCloudLink) {
      debugPrint(
        '📡 [数据流-参数加载] 4G数传：暂停数据流（${_dtuCloudParamLoadStreamHz.toInt()}Hz），优先 PARAM_VALUE',
      );
      _requestDataStreamsStop();
    } else {
      debugPrint('📡 [数据流-参数加载] 普通链路：调整必要数据流到 4Hz');
      _requestDataStreamsAtHz(4);
    }
  }

  /// 连接建立后发起 MAVLink 拉参/数据流。
  ///
  /// [shouldAutoRequestUsbParams]：是否进入「参数优先」节奏（延后任务下载等）。
  /// 现策略：除 4G / 远程协助外一律尝试自动拉参；USB 与其它链路一致。
  void _runMavlinkLinkInitAfterConnect({
    required bool shouldAutoRequestUsbParams,
    bool usbAutoRecover = false,
  }) {
    if (!_connectionService.isConnected || isMspProtocol) return;
    if (_isMavlinkRemoteGuestLink) {
      debugPrint('📡 [远程协助] 连接：低频率数据流，跳过自动拉参与任务下载');
      _requestDataStreamsImmediately();
      Future.delayed(const Duration(milliseconds: 400), () {
        if (_connectionService.isConnected) {
          _requestAutopilotVersion(allowDefer: true);
        }
      });
      return;
    }

    final willAutoLoadParams =
        shouldAutoRequestUsbParams &&
        _planAutoParameterListOnConnect(
          usbAutoRecover: _isUsbConnection && usbAutoRecover,
        );
    if (willAutoLoadParams) {
      final linkName = _isUsbConnection
          ? 'USB'
          : '${_connectionService.currentType}';
      debugPrint('🔄 [$linkName] 自动加载参数列表');
      _requestParameterListAfterHeartbeat();
    }

    _requestDataStreamsImmediately();

    if (willAutoLoadParams) {
      debugPrint('⚡ [参数优先] 自动拉参阶段：延后版本/任务请求，优先参数下载');
      _deferMissionDownloadRequest = true;
    } else {
      Future.delayed(const Duration(milliseconds: 400), () {
        _requestAutopilotVersion(allowDefer: true);
      });
      // 固件识别兜底：INAV / Betaflight 是"静默等请求"的，不主动 probe
      // 就永远只有 unknown，设备页会按 ArduPilot 显示并跳进 AP 参数页。
      // 3 秒后协议仍未知就主动发一次 MSP_API_VERSION（AP 收到会忽略，
      // 不会干扰现有链路）。
      Future.delayed(const Duration(seconds: 3), () async {
        if (!_connectionService.isConnected) return;
        if (currentProtocol != ProtocolType.unknown) return;
        debugPrint('🔎 [协议] 3 秒仍未识别，主动探测 MSP（INAV/BF 静默等请求）');
        try {
          final ok = await _connectionService.probeMspProtocol();
          if (ok && _connectionService.isConnected) {
            _connectionService.forceDetectedProtocol(
              ProtocolType.msp,
              'auto_probe_after_3s',
            );
            debugPrint('✅ [协议] MSP 探测成功，按 INAV/BF 处理');
          } else {
            debugPrint('ℹ️ [协议] MSP 无响应，保持当前判定');
          }
        } catch (e) {
          debugPrint('⚠️ [协议] MSP 探测异常: $e');
        }
      });
      Future.delayed(const Duration(milliseconds: 600), () {
        _requestVideoStreamInformation();
      });
      Future.delayed(const Duration(milliseconds: 800), () {
        if (!_connectionService.isConnected) return;
        // BLE 不自动下载任务：任务走 MAVFTP 读文件，会持续占用链路。
        // 实测 FILE_TRANSFER_PROTOCOL(ID 110) 占到 9Hz，把 25 帧/s 的模块
        // 吞吐吃掉近半，ATTITUDE 被挤到 1~3Hz，手拨飞控就明显跟不上。
        // 用户进「任务」页时再按需下载。
        if (_isBleConnection || _isDtuCloudLink || _isMavlinkRemoteGuestLink) {
          // 4G/远程协助同样跳过：窄带宽链路上 MISSION_ITEM_INT 洪峰会和
          // 姿态抢带宽，且这些链路的"只留最新包"背压不保护任务消息，
          // 丢一条就要 10s×3 重试，期间姿态明显卡顿。
          debugPrint('⏸️ [任务] 受限链路不自动下载任务，进任务页时再拉');
          return;
        }
        if (currentProtocol == ProtocolType.mavlink ||
            currentProtocol == ProtocolType.mavlink2) {
          downloadMissionFromFc();
        }
      });
    }
  }

  /// 自动连接/重连触发的 connected 是否应发起全量 PARAM_REQUEST_LIST（会清空缓存）。
  /// 返回 false 时可能改为补发定向 probe 或直接跳过。
  /// 注意：SPP/BLE 仅数据流降频，仍应自动拉参；仅 4G 数传与远程协助 Guest 跳过。
  bool _planAutoParameterListOnConnect({required bool usbAutoRecover}) {
    // 蓝牙也在连上后自动拉参数文件。以前整包要十几秒，会把姿态挤死，
    // 所以改成等「飞控设置」再拉。现在 iPhone 上 param.pck 一次能拉完，
    // 拉的时候遥测会让路，拉完再恢复，不点飞控设置也会出参数。
    if (_isDtuCloudLink || _isMavlinkRemoteGuestLink) {
      final link = _isDtuCloudLink ? '4G数传' : AppText.ui('远程协助');
      debugPrint('⏸️ [参数列表] $link 连接/重连不自动全量拉参，请在参数页手动刷新');
      return false;
    }
    if (hasMultipleAutopilotTargets) {
      debugPrint('⏸️ [参数列表] 已识别多个飞控 SYS ID，连接/重连不自动全量拉参');
      return false;
    }
    if (_isUsbConnection &&
        !isMspProtocol &&
        currentProtocol != ProtocolType.mavlink &&
        currentProtocol != ProtocolType.mavlink2) {
      debugPrint('⏸️ [USB连接] 非 MAVLink 协议，跳过自动 PARAM_REQUEST_LIST');
      return false;
    }

    final cached = _parameters.length;

    if (_isLoadingParameters && cached > 0) {
      debugPrint('⏸️ [参数列表] 全量加载进行中且已有 $cached 个参数，跳过自动重连触发的全量重拉');
      return false;
    }

    if (!_isLoadingParameters &&
        cached >= 50 &&
        _lastParamLoadCompleteTime != null &&
        DateTime.now().difference(_lastParamLoadCompleteTime!) <
            _autoParamReloadCooldownAfterComplete) {
      final ago = DateTime.now()
          .difference(_lastParamLoadCompleteTime!)
          .inSeconds;
      debugPrint('⏸️ [参数列表] $cached 个参数已于 ${ago}s 前加载完成，跳过自动重连全量重拉');
      return false;
    }

    if (usbAutoRecover && !_isLoadingParameters && cached >= 100) {
      debugPrint('📋 [USB连接] 已有 $cached 个参数，补发定向 PARAM_REQUEST_LIST（保留缓存）');
      _sendParamListProbeWithoutReset(reason: 'usb_auto_recover_with_cache');
      return false;
    }

    return true;
  }

  /// 等待HEARTBEAT后再请求参数列表
  /// 关键修复：确保在请求参数列表时，systemId和componentId已经正确设置
  void _requestParameterListAfterHeartbeat() {
    if (!_connectionService.isConnected) {
      return;
    }
    if (_isDtuCloudLink || _isMavlinkRemoteGuestLink) {
      return;
    }
    if (_suppressAutoParamRequest) {
      debugPrint('📋 [参数列表] 跳过自动拉参（写第二批流程中）');
      return;
    }
    if (hasMultipleAutopilotTargets) {
      debugPrint('⏸️ [参数列表] 多飞控链路跳过 HEARTBEAT 后自动全量拉参');
      _skipAutomaticFullParameterLoadForMultipleTargets();
      return;
    }

    // 连接后 HEARTBEAT 选主窗口进行中：等窗口结束再定向拉参，避免对杂散 SYSID 1 开拉。
    if (_heartbeatWindowTimer != null && _activeDisplayVehicle == null) {
      if (!_heartbeatParamWaitArmed) {
        _heartbeatParamWaitArmed = true;
        debugPrint('⏳ [参数请求] HEARTBEAT 选主窗口进行中，窗口结束后再拉参');
        _pendingParamRequest = () {
          _heartbeatParamWaitArmed = false;
          requestParameterList(force: true);
        };
      }
      return;
    }

    // 如果已经收到HEARTBEAT或已有明确目标，尽快请求参数列表（USB 优先低时延）。
    final (knownSys, knownComp) = _mavlinkParamCommandTarget();
    if (_hasReceivedHeartbeat || (knownSys > 0 && knownComp > 0)) {
      _heartbeatParamWaitArmed = false;
      _isHuaweiDevice()
          .then((isHuawei) {
            final int delayMs;
            if (_isUsbConnection) {
              delayMs = isHuawei ? 200 : 80;
            } else {
              delayMs = isHuawei ? 2000 : 1000;
            }
            if (isHuawei) {
              debugPrint(
                '📱 [华为设备] HEARTBEAT已收到，延迟${(delayMs / 1000).toStringAsFixed(2)}秒后请求参数列表',
              );
            }
            Future.delayed(Duration(milliseconds: delayMs), () {
              if (_connectionService.isConnected) {
                requestParameterList();
              }
            });
          })
          .catchError((error) {
            final fallbackDelay = _isUsbConnection
                ? const Duration(milliseconds: 80)
                : const Duration(seconds: 1);
            Future.delayed(fallbackDelay, () {
              if (_connectionService.isConnected) {
                requestParameterList();
              }
            });
          });
      return;
    }

    // 禁止对 0/0 同步重入 requestParameterList（会刷屏且永远发不出 PARAM_REQUEST_LIST）。
    if (_heartbeatParamWaitArmed) {
      return;
    }
    _heartbeatParamWaitArmed = true;
    debugPrint('⏳ [参数请求] 尚未收到HEARTBEAT，等待飞控心跳后再定向拉参（禁止 0/0 广播）');
    _pendingParamRequest = () {
      _heartbeatParamWaitArmed = false;
      requestParameterList(force: true);
    };

    // 若长时间未收到 HEARTBEAT，清理待执行回调，避免旧回调泄漏到后续会话。
    final timeoutSeconds = _isUsbConnection ? 2 : (Platform.isIOS ? 15 : 8);
    _heartbeatWaitTimer?.cancel();
    _heartbeatWaitTimer = Timer(Duration(seconds: timeoutSeconds), () {
      if (!_hasReceivedHeartbeat && _pendingParamRequest != null) {
        debugPrint(
          '⏰ [参数请求] HEARTBEAT在${timeoutSeconds}秒内仍未到达，放弃本轮自动拉参（可手动刷新）',
        );
        _pendingParamRequest = null;
        _heartbeatWaitTimer = null;
        _heartbeatParamWaitArmed = false;
      }
    });
  }

  void _sendParamListProbeWithoutReset({required String reason}) {
    if (!_connectionService.isConnected) return;
    if (_isDtuCloudLink) return;
    final (targetSystem, targetComponent) = _mavlinkParamCommandTarget();
    debugPrint(
      '📋 [参数列表] HEARTBEAT后补发定向PARAM_REQUEST_LIST reason=$reason target=$targetSystem/$targetComponent',
    );
    unawaited(
      MavlinkCommandBuilder.requestParamList(
            _connectionService,
            targetSystem,
            targetComponent,
          )
          .then((ok) {
            if (!ok) {
              debugPrint('⚠️ [参数列表] HEARTBEAT后补发失败（将由后续重试兜底）');
            }
          })
          .catchError((e) {
            debugPrint('⚠️ [参数列表] HEARTBEAT后补发异常: $e');
          }),
    );
  }

  void _requestParameterList({bool force = false}) {
    // debugPrint('📋 [参数列表] ⚡⚡⚡ _requestParameterList被调用 ⚡⚡⚡');
    if (!_connectionService.isConnected) {
      // debugPrint('⚠️ [参数列表] 未连接，无法请求参数列表');
      _alertService.addAlert(4, AppText.ui('未连接，无法请求参数列表'), 'SYSTEM');
      return;
    }

    if (force) {
      if (_isLoadingParameters) {
        // 重复触发保护（真机日志 2026-12-08）：
        // 选主窗口、心跳到达、页面刷新会在几百毫秒内各调一次 force。
        // 旧逻辑无条件 abort 重开，第一轮 FTP 刚 Open 完（session=0/seq=1）
        // 就被第二轮用同一 session 从头发 seq=1，两套会话的响应互相作废，
        // 25s 预算里一个字节都攒不下 —— 现场就是「一直转圈 → 超时 → 回退逐条」。
        // 本轮刚开始说明它还有充分机会推进，直接忽略这次强制请求。
        // 锚点用「实际开始时间」，缺失时退回「上次请求时间」——请求在
        // 等载具对象进网络图时会重试若干次，那段时间 _paramLoadStartTime
        // 还是 null，只认它会漏掉 1 秒内的第二次 force（真机正是这种时序）。
        final started = _paramLoadStartTime;
        final anchor = started ?? _lastParamRequestTime;
        final age = anchor == null ? null : DateTime.now().difference(anchor);
        if (age != null && age < const Duration(seconds: 6)) {
          debugPrint(
            '⏸️ [参数列表] 忽略重复的强制拉参（本轮已开始 ${age.inMilliseconds}ms，'
            '不中止以免 FTP 会话 seq 撞车）',
          );
          return;
        }
        debugPrint('🔄 [参数列表] 强制请求：中止残留加载态');
        _forceResetParameterLoadStateOnly();
      }
      _lastParamRequestTime = null;
    } else {
      // 若卡在「加载中」但长时间未收到任一参数，自动复位（避免永远进不了 [_requestParameterList]）
      if (_isLoadingParameters) {
        final started = _paramLoadStartTime;
        final stuck =
            started != null &&
            DateTime.now().difference(started) > const Duration(seconds: 22) &&
            _parameters.isEmpty &&
            _parameterLoaded == 0;
        if (!stuck) {
          debugPrint('⏸️ [参数列表] 参数加载中，跳过重复请求（避免进度条闪烁）');
          return;
        }
        debugPrint('🔄 [参数列表] 加载卡住（>22s 无参数），自动重置并重试');
        _forceResetParameterLoadStateOnly();
      }

      // 防抖检查：默认10秒；USB按 MP 体验缩短到2秒。
      final now = DateTime.now();
      if (_lastParamRequestTime != null) {
        final timeSinceLastRequest = now.difference(_lastParamRequestTime!);
        if (timeSinceLastRequest < _paramRequestDebounceInterval) {
          debugPrint(
            '⏸️ [参数列表] 距离上次请求仅${timeSinceLastRequest.inSeconds}秒，跳过本次请求（防抖机制，避免进度条闪烁）',
          );
          return;
        }
      }
    }

    // 更新最后请求时间
    final now = DateTime.now();
    _lastParamRequestTime = now;

    final (targetSystem, targetComponent) = _mavlinkParamCommandTarget();
    if (targetSystem <= 0 || targetComponent <= 0) {
      debugPrint('⏳ [参数列表] 尚未学习明确飞控目标，等待 HEARTBEAT，禁止广播 0/0');
      _lastParamRequestTime = null;
      _requestParameterListAfterHeartbeat();
      return;
    }
    var parameterContext = MavlinkNetwork.instance.vehicleFor(
      connectionId: missionTargetConnectionId,
      systemId: targetSystem,
    );
    // 回退：connectionId 在重连/切换链路时会变，而心跳锚定的载具用的是
    // 当时那条链路的 id。只按 connectionId 查会一直查不到，实测要空等
    // 2.5~3 秒（重试十几次）才等到下一次心跳重建对象。
    // 载具按 systemId 唯一，回退匹配是安全的。
    parameterContext ??= () {
      for (final v in MavlinkNetwork.instance.vehicles) {
        if (v.systemId == targetSystem) return v;
      }
      return null;
    }();
    if (parameterContext == null) {
      // 连接瞬间常尚未收到 AUTOPILOT1 心跳，网络对象图为空；不得静默放弃。
      debugPrint(
        '⚠️ [参数列表] 目标 $targetSystem/$targetComponent 尚未进入网络对象图，500ms 后重试',
      );
      _lastParamRequestTime = null;
      // 载具对象要等下一个 AUTOPILOT1 心跳才会出现在网络图里（1Hz）。
      // 500ms 一次会白等 1.5~2 秒，150ms 探到就立刻走。
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!_connectionService.isConnected) return;
        if (_isLoadingParameters &&
            _parameters.length >= _minPlausibleFullParamCount) {
          return;
        }
        requestParameterList(
          force: _parameters.length < _minPlausibleFullParamCount,
        );
      });
      return;
    }
    parameterContext
      ..generation += 1
      ..parameters.clear();
    if (kDebugMode &&
        _autopilotParamListSystemId > 0 &&
        (_telemetryData.systemId != targetSystem ||
            _telemetryData.componentId != targetComponent)) {
      debugPrint(
        '📋 [参数列表] 使用飞控 AUTOPILOT1 作为参数目标: $targetSystem/$targetComponent（遥测当前 ${_telemetryData.systemId}/${_telemetryData.componentId}）',
      );
    }

    // 关键修复：添加日志输出当前的systemId和componentId，便于调试
    debugPrint(
      '📋 [参数列表] 开始请求参数列表: protocol=$currentProtocol, systemId=$targetSystem, componentId=$targetComponent, 已收到HEARTBEAT=$_hasReceivedHeartbeat',
    );

    // 锁定本轮拉参目标，直到完成/中止（多 SYSID 心跳不得改写过滤）
    _paramLoadLockedSystemId = targetSystem;
    _paramLoadLockedComponentId = targetComponent == 1 ? targetComponent : 1;
    _autopilotParamListSystemId = targetSystem;
    _autopilotParamListComponentId = targetComponent == 1 ? 1 : targetComponent;
    _heartbeatParamWaitArmed = false;

    // 重置参数加载状态
    // 参考：AGC/android工程 MainActivity.java 第3760-3778行
    _isLoadingParameters = true;
    _paramBackgroundGapFill = false;
    _parameterCount = 0;
    _parameterLoaded = 0;
    _lastParamReceivedTime = null;
    _lastParamProgressTime = null;
    _lastParamStallRetryTime = null;
    _paramStallRetryCount = 0;
    _lastStoredParamCount = 0; // 重置参数增长检测
    _lastParamCountCheckTime = null; // 重置检查时间
    _paramLoadStartTime = DateTime.now(); // 用于最大等待判断
    _paramDownloadStartAt = _paramLoadStartTime;
    _paramFirstValueAt = null;
    _paramLastRateLogAt = null;
    _paramRateSnapshotCount = 0;
    _paramSlowWindowWarnAt = null;
    _lastByNameParamResponseLogAt = null;
    _receivedParamIndices.clear(); // 用于 BLE 按 index 补拉
    _bleGapFillDeadline = null;
    if (_isDtuCloudLink) {
      _dtuFullParameterCacheReady = false;
    }
    _parameters.clear(); // 清空旧参数，重新加载
    _parameterTypes.clear();
    _paramSyncStage = ParamSyncStage.idle;
    _ftpParamDownloadPercent = -1;
    _lastParamPckBytes = null;
    _paramPckFallbackReason = null;

    final scenario = _paramLoadPerformanceScenario;
    if (scenario != null) {
      PerformanceMonitor().startScenario(scenario);
      _recordParamLoadEvent('request_list_start');
      if (_isAppleBleConnection) {
        _recordParamLoadEvent('apple_ble_request_list_start');
      }
    }

    // 新一轮拉参开始，取消上一轮“拉参后实时流兜底检查”。
    _postParamRealtimeWatchdogTimer?.cancel();
    _postParamRealtimeWatchdogTimer = null;

    // 取消之前的超时检查
    _paramLoadTimeoutTimer?.cancel();
    _paramLoadTimeoutTimer = null;

    // 请求数据流（参数加载期间降低关键数据流到10Hz，非关键数据流停止，以最大化参数传输带宽）
    // 原因：BLE带宽有限（约30-31Hz），如果所有数据流都以50Hz发送，会挤占参数消息的传输机会
    // 解决方案：参数加载期间降低数据流频率，释放约80%的BLE带宽用于参数传输
    _requestDataStreamsForParamLoading(); // 恢复：参数加载期间降低数据流频率
    // _requestDataStreams(); // 参数加载完成后恢复50Hz（在_onParameterLoadComplete中调用）

    // 显示参数加载开始提示
    _alertService.addAlert(6, AppText.ui('开始请求参数列表...'), 'SYSTEM');

    // debugPrint('📋 [参数列表] 重置参数加载状态: _isLoadingParameters=true, _parameterCount=0, _parameterLoaded=0');
    notifyListeners();
    // debugPrint('✅ [参数列表] notifyListeners()调用完成，UI应显示加载状态');

    // MP 路径：先用短超时探测 param.pck，失败才启动传统 PARAM。
    final sessionId = ++_paramLoadSessionId;
    if (_connectionService.isConnected) {
      unawaited(
        _loadParametersMpStyle(
          sessionId: sessionId,
          targetSystem: targetSystem,
          targetComponent: targetComponent,
          parameterContext: parameterContext,
        ),
      );
      return;
    }
    // 连接状态在初始化期间发生切换时，保留旧设备特例作为兜底。
    _isHuaweiDevice()
        .then((isHuawei) {
          if (isHuawei) {
            debugPrint('📱 [华为设备] 使用增强的参数加载策略');

            // 华为设备：延迟200ms再发送第一次请求（确保连接稳定）
            Future.delayed(const Duration(milliseconds: 200), () {
              if (_connectionService.isConnected && _isLoadingParameters) {
                MavlinkCommandBuilder.requestParamList(
                  _connectionService,
                  targetSystem,
                  targetComponent,
                ).then((result) {
                  if (result) {
                    debugPrint('✅ [华为设备] 第1次参数请求已发送');
                  } else {
                    debugPrint('❌ [华为设备] 第1次参数请求发送失败');
                  }
                });
              }
            });

            // 华为设备：增加重试次数（3秒、5秒、8秒）
            Timer(const Duration(seconds: 3), () {
              if (_isLoadingParameters &&
                  _parameterLoaded == 0 &&
                  _connectionService.isConnected) {
                debugPrint('📱 [华为设备] 3秒内未收到参数，第2次重试');
                MavlinkCommandBuilder.requestParamList(
                  _connectionService,
                  targetSystem,
                  targetComponent,
                );
              }
            });

            Timer(const Duration(seconds: 5), () {
              if (_isLoadingParameters &&
                  _parameterLoaded == 0 &&
                  _connectionService.isConnected) {
                debugPrint('📱 [华为设备] 5秒内未收到参数，第3次重试');
                MavlinkCommandBuilder.requestParamList(
                  _connectionService,
                  targetSystem,
                  targetComponent,
                );
              }
            });

            Timer(const Duration(seconds: 8), () {
              if (_isLoadingParameters &&
                  _parameterLoaded == 0 &&
                  _connectionService.isConnected) {
                debugPrint('📱 [华为设备] 8秒内未收到参数，第4次重试');
                MavlinkCommandBuilder.requestParamList(
                  _connectionService,
                  targetSystem,
                  targetComponent,
                );
              }
            });

            // 华为设备：延长超时时间到10秒
            _paramLoadTimeoutTimer = Timer(const Duration(seconds: 10), () {
              _checkParamLoadTimeout();
            });
          } else {
            // 非华为设备：BLE 使用延迟首包 + 多次重试，其他连接立即请求 + 单次重试
            final isBleConnection =
                _connectionService.currentType == ConnectionType.bluetooth &&
                !_connectionService.isClassicBluetooth;
            void sendParamListRequest({String? reason}) {
              final (ts, tc) = _mavlinkParamCommandTarget();
              if (reason != null) {
                debugPrint(
                  '📋 [参数列表] 发送 PARAM_REQUEST_LIST ($reason) → $ts/$tc',
                );
              }
              MavlinkCommandBuilder.requestParamList(_connectionService, ts, tc)
                  .then((result) {
                    if (result && isBleConnection) {
                      debugPrint('📋 [参数列表-BLE] PARAM_REQUEST_LIST 已发送');
                    }
                  })
                  .catchError((error) {
                    if (isBleConnection) {
                      debugPrint('❌ [参数列表-BLE] 请求异常: $error');
                    }
                  });
            }

            void retryIfSparse(String tag) {
              if (!_isLoadingParameters || !_connectionService.isConnected)
                return;
              if (_parameters.length >= _minPlausibleFullParamCount) return;
              debugPrint('📋 [参数列表-$tag] 仅收到 ${_parameters.length} 个参数，重试全量拉参');
              sendParamListRequest(reason: '$tag-retry');
            }

            if (isBleConnection) {
              // BLE：延迟 300ms 再发首包，确保 10Hz 数据流已生效，再请求参数
              debugPrint('📋 [参数列表-BLE] 延迟 300ms 后发送首包，并将在 3/5/8 秒无参数时重试');
              Future.delayed(const Duration(milliseconds: 300), () {
                if (_connectionService.isConnected && _isLoadingParameters) {
                  sendParamListRequest(reason: 'BLE-first');
                }
              });
              Timer(const Duration(seconds: 3), () => retryIfSparse('BLE'));
              Timer(const Duration(seconds: 5), () => retryIfSparse('BLE'));
              Timer(const Duration(seconds: 8), () => retryIfSparse('BLE'));
            } else if (_isUsbConnection) {
              // Windows/USB 串口：首次进入飞控设置时飞控可能尚未就绪，定向 AUTOPILOT1 并多次重试。
              debugPrint('📋 [参数列表-USB] 定向 AUTOPILOT1 发送首包，参数不足时 3/5/8 秒重试');
              sendParamListRequest(reason: 'USB-first');
              Timer(const Duration(seconds: 3), () => retryIfSparse('USB'));
              Timer(const Duration(seconds: 5), () => retryIfSparse('USB'));
              Timer(const Duration(seconds: 8), () => retryIfSparse('USB'));
            } else {
              sendParamListRequest(reason: 'default-first');
            }
            // 启动超时检查：10 秒后首次检查
            _paramLoadTimeoutTimer = Timer(const Duration(seconds: 10), () {
              _checkParamLoadTimeout();
            });
            if (!isBleConnection) {
              // 非 BLE：仅 3 秒无参数时重试一次
              Timer(const Duration(seconds: 3), () {
                if (_isLoadingParameters && _parameterLoaded == 0) {
                  MavlinkCommandBuilder.requestParamList(
                    _connectionService,
                    targetSystem,
                    targetComponent,
                  );
                }
              });
            }
          }
        })
        .catchError((error) {
          // 如果检测失败，使用默认逻辑；BLE 仍使用延迟首包 + 多次重试
          debugPrint('⚠️ [设备检测] 检测失败，使用默认参数加载策略: $error');
          final isBleConnection =
              _connectionService.currentType == ConnectionType.bluetooth &&
              !_connectionService.isClassicBluetooth;
          void sendParamListRequest() {
            MavlinkCommandBuilder.requestParamList(
              _connectionService,
              targetSystem,
              targetComponent,
            );
          }

          if (isBleConnection) {
            Future.delayed(const Duration(milliseconds: 300), () {
              if (_connectionService.isConnected && _isLoadingParameters)
                sendParamListRequest();
            });
            for (final sec in [3, 5, 8]) {
              Timer(Duration(seconds: sec), () {
                if (_isLoadingParameters &&
                    _parameterLoaded == 0 &&
                    _connectionService.isConnected) {
                  sendParamListRequest();
                }
              });
            }
          } else {
            sendParamListRequest();
          }
          _paramLoadTimeoutTimer = Timer(const Duration(seconds: 10), () {
            _checkParamLoadTimeout();
          });
        });
  }

  /// 启动整包看门狗：盯「进入读取」和「进度停滞」两个窗口。
  ///
  /// 两段判据分开，是为了不误杀本来就慢的合法路径：`@PARAM/param.pck` 的
  /// Open 要飞控现场生成整包（F405 上 3~6s），这段时间本来就收不到字节；
  /// 而一旦进入读取，正常链路的包间隔是几十毫秒，连续几秒不涨就是真卡了。
  void _startParamPckWatchdog(MavlinkFtpService ftp, ParamPckLink link) {
    _stopParamPckWatchdog();
    final openGrace = ParamPckPolicy.openGraceFor(
      link,
      slowSerial: _isSlowSerialLink,
    );
    final stallGrace = ParamPckPolicy.stallGraceFor(
      link,
      slowSerial: _isSlowSerialLink,
    );
    _paramPckWatchdog = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (!_isLoadingParameters || !_connectionService.isConnected) {
        t.cancel();
        return;
      }
      final now = DateTime.now();
      final readingSince = _paramPckReadingStartedAt;
      final progressAt = _paramPckLastProgressAt;
      final activityAt = _paramPckLastActivityAt;
      // 「有响应」和「百分比前进」取较新的一个作为活性锚点：
      // 中间有重试/补洞/重开 session 时百分比不动，但收到响应说明链路活着。
      DateTime? lastSign;
      if (progressAt != null && activityAt != null) {
        lastSign = progressAt.isAfter(activityAt) ? progressAt : activityAt;
      } else {
        lastSign = progressAt ?? activityAt;
      }
      final anchor = lastSign ?? readingSince ?? _paramPckAttemptStartedAt;
      final limit = lastSign != null || readingSince != null
          ? stallGrace
          : openGrace;
      final idle = now.difference(anchor);
      if (idle < limit) return;
      _paramPckAbortedByWatchdog = true;
      t.cancel();
      debugPrint(
        '⏱️ [参数列表-MAVFTP] ${link.name} '
        '${lastSign == null ? "迟迟没有字节" : "进度停滞"} '
        '${idle.inMilliseconds}ms（窗口 ${limit.inSeconds}s），'
        '主动中止本次整包尝试',
      );
      ftp.requestAbort();
    });
  }

  void _stopParamPckWatchdog() {
    _paramPckWatchdog?.cancel();
    _paramPckWatchdog = null;
  }

  /// 看门狗中止后是否直接放弃整包、回退逐条（2026-12-18）。
  ///
  /// - 有线：保持 12-11 现场口径「首次失败/超时即切」，逐条很快。
  /// - BLE：只有「一个字节都没读到」才判死；只要读到过字节，说明链路能走
  ///   FTP，一次停滞更像丢响应/模块缓冲打满，应该带着更小读块（下一档
  ///   readSize）重开 session 再试 —— 这正是 12-01 修 42% 卡死的救命链，
  ///   12-13 的看门狗曾用无条件 break 把它整条绕过。
  bool _shouldGiveUpAfterWatchdog(ParamPckLink link) =>
      link == ParamPckLink.wired || _paramPckLastPercent <= 0;

  Future<void> _loadParametersMpStyle({
    required int sessionId,
    required int targetSystem,
    required int targetComponent,
    required VehicleContext parameterContext,
  }) async {
    bool sessionAlive() =>
        sessionId == _paramLoadSessionId &&
        _isLoadingParameters &&
        _connectionService.isConnected;

    /// 切回传统 PARAM_REQUEST_LIST。蓝牙这类「按策略跳过」不打扰用户。
    Future<void> fallback(String reason, {bool notifyUser = true}) async {
      _stopParamPckWatchdog();
      if (!sessionAlive()) return;
      _paramPckFallbackReason = notifyUser ? reason : null;
      debugPrint('⚠️ [参数列表-MAVFTP] 快速路径失败，回退 PARAM: $reason');
      if (notifyUser) {
        _alertService.addAlert(
          6,
          AppText.tr(
            '参数文件读取失败，已切换逐条读取',
            'Parameter file failed, falling back to per-parameter read',
          ),
          'SYSTEM',
        );
      }
      // 回退传统 LIST：进度重新交给 PARAM_VALUE 计数，避免 FTP 残留百分比。
      BleTimeline.mark('params_fallback', extra: {'reason': reason});
      _paramSyncStage = ParamSyncStage.paramList;
      _ftpParamDownloadPercent = -1;
      notifyListeners();
      await MavlinkCommandBuilder.requestParamList(
        _connectionService,
        targetSystem,
        targetComponent,
      );
      _paramLoadTimeoutTimer?.cancel();
      _paramLoadTimeoutTimer = Timer(
        const Duration(seconds: 4),
        _checkParamLoadTimeout,
      );
      // 逐条回退要跑 2~5 分钟（1099 个参数），不能一直停在 1Hz 极简预算，
      // 否则用户看到的是"姿态死了"。补一条 4Hz 姿态：约 160B/s，
      // 不至于把 PARAM_VALUE 饿死，又保住界面的基本跟手。
      if (_isSlowSerialLink) {
        unawaited(sendSetMessageInterval(messageId: 30, rateHz: 4));
      }
    }

    try {
      if (_isBleConnection) {
        // 静音 511 是排队发出的（每条间隔 80ms）。这里等它们下发完，
        // 再留半秒让飞控把已经在途的遥测排空，然后才 Open param.pck。
        // 2026-12-18：原来只对 Apple 等，安卓不等 → 拉参开头 1~2 秒里
        // 511 命令及其 COMMAND_ACK 和 Reset/Open 抢链路，首包更容易丢。
        // 统一等它们排空，所有 BLE 都从干净链路开始。
        final quietCount =
            _resolveStreamBudget(paramLoading: true).effectivePlan.length;
        await Future<void>.delayed(
          Duration(milliseconds: 80 * quietCount + 600),
        );
        if (!sessionAlive()) return;
      }
      // 统一策略（2026-12-01）：**所有端、所有连接方式都先走整包**。
      // USB/串口、TCP/UDP/4G DTU、BLE（Android/iOS/macOS/Windows）、
      // 经典蓝牙 SPP 一视同仁；单包尺寸、重试次数、总预算全部交给
      // [ParamPckPolicy]，逐条 PARAM_REQUEST_LIST 只作兜底。
      //
      // 历史坑：曾按「FTP 最多 251 字节数据」的最坏情况卡 MTU ≥ 270，
      // 把 iOS（CoreBluetooth 固定 185）与 Windows（win_ble 报不出 MTU）
      // 整条通道挡死，只剩安卓和有线在拉参数文件；经典蓝牙还被直接跳过。
      // 现在 MTU 只用于「必要时收窄读块」，不再当准入门槛。
      final link = _paramPckLink;
      // null = 这条链路报不出协商值（Windows win_ble / 刚连上还没收到 MTU 事件）
      final int? measuredMtu =
          _isBleConnection ? _connectionService.bleMeasuredMtu : null;
      final List<int> readSizeTiers = ParamPckPolicy.readSizeTiersFor(
        link,
        mtu: measuredMtu,
        appleBle: _isAppleBleConnection,
      );
      // 按机型记忆：同一台设备上次整包失败也只提示，不再阻断整包。
      if (link != ParamPckLink.wired) {
        final known =
            await BleBulkDownloadMemory.supports(_paramPckDeviceName);
        if (known == false) {
          debugPrint('ℹ️ [参数列表-MAVFTP] 该设备上次整包失败，仍按统一策略重试整包');
        }
      }
      // 进入 FTP 阶段：此后的进度来自 MAVFTP 字节流，而不是 PARAM_VALUE 计数。
      BleTimeline.mark('params_mavftp_start', extra: {
        'link': link.name,
        'mtu': measuredMtu ?? -1,
        'read': readSizeTiers.first,
      });
      _paramSyncStage = ParamSyncStage.ftpDownload;
      _paramPckFallbackReason = null;
      _ftpParamDownloadPercent = 0;
      _ftpRetryNote = null;
      notifyListeners();
      _initFtpService();
      final ftp = _ftpService;
      if (ftp == null) {
        await fallback('MAVFTP 目标不可用');
        return;
      }

      final startedAt = DateTime.now();
      // 预算按链路给：Apple BLE 45s（CoreBluetooth 固定 185，
      // 模拟 MTU 185 的真机实测 48B 读块需 33~35s），其余 BLE / SPP 25s，
      // 有线与网络 26s。都远快于逐条（100s+）。
      final overallBudget = ParamPckPolicy.budgetFor(
        link,
        appleBle: _isAppleBleConnection,
        slowSerial: _isSlowSerialLink,
      );
      debugPrint(
        '📥 [参数列表-MAVFTP] 统一整包：链路=${link.name} '
        'MTU=${measuredMtu ?? '未知'} 读块=${readSizeTiers.join('/')}B '
        '通道=${_isBleConnection ? '顺序读(客户端节奏)' : (_isAppleBleConnection ? '流水线(客户端节奏)' : 'burst')} '
        '预算=${overallBudget.inSeconds}s 重试=$_paramPckMaxFetchAttempts 次',
      );
      Object? lastError;
      var lastStage = 'download';

      // 传输与解码分两层：拿到字节先留住，只有「压根没拿到文件」才回退；
      // 解码失败（丢包空洞 / 尾部截断）先重下，重下拿到相同内容就立即早停。
      for (var attempt = 1;
          attempt <= _paramPckMaxFetchAttempts;
          attempt++) {
        if (!sessionAlive()) return;
        if (DateTime.now().difference(startedAt) > overallBudget) {
          lastError = '超过 ${overallBudget.inSeconds}s 总时限';
          if (link != ParamPckLink.wired) {
            unawaited(BleBulkDownloadMemory.remember(
              _paramPckDeviceName,
              false,
            ));
          }
          debugPrint('⏳ [参数列表-MAVFTP] $lastError，停止重试');
          break;
        }
        if (attempt > 1) {
          // 不清零进度：清零会造成"进度反复从头爬"的观感（用户以为在死循环）。
          // 重试是从 0 重下，但进度条保持单调，配合文案即可。
          debugPrint('🔁 [参数列表-MAVFTP] 第 $attempt 次重试，'
              '上次进度 ${_ftpParamDownloadPercent}%');
          await Future<void>.delayed(_paramPckRetryDelay);
          if (!sessionAlive()) return;
        }
        // 读块随重试逐级收窄（只有「BLE 且 MTU 报不出来」才有降级序列）。
        final int readSize =
            readSizeTiers[attempt - 1 < readSizeTiers.length
                ? attempt - 1
                : readSizeTiers.length - 1];
        if (attempt > 1 && sessionAlive()) {
          // 重试时进度数字会停在上一轮的位置，必须给一句说明，
          // 否则用户看到的就是「卡在 42% 不动」。
          _ftpRetryNote =
              '重试 $attempt/$_paramPckMaxFetchAttempts · 读块 ${readSize}B';
          notifyListeners();
        }

        try {
          // 每一轮都重置看门狗计时：新一轮的 Open/读取照常给满窗口，
          // 但「首次失败就直接切」的判据在 catch 里按下述规则执行。
          _paramPckAbortedByWatchdog = false;
          _paramPckAttemptStartedAt = DateTime.now();
          _paramPckReadingStartedAt = null;
          _paramPckLastProgressAt = null;
          _paramPckLastActivityAt = null;
          _paramPckLastPercent = -1;
          _startParamPckWatchdog(ftp, link);
          final packed = await ftp.getFile(
            '@PARAM/param.pck?withdefaults=1',
            maxAttempts: 1,
            // 硬截止：整次下载（burst 多轮 + 补洞 + 重开）不得超过本链路预算。
            // 以前预算只在「每次 attempt 之间」检查，单次 getFile 内部
            // 有 256 轮 × 6s 的空间，链路一停就表现为界面卡在某个百分比。
            deadline: startedAt.add(overallBudget),
            // BLE 模块 UART→BLE 桥吞吐有限：239B/包猛推会冲垮缓冲。
            // 48B 是小米 Pad 真机实测最优：80B 虽在独立 Python 脚本里更快，
            // 但在 App 的高频写入节奏下反而冲垮模块缓冲、重传暴增，
            // 实测拉参从 6~8s 恶化到 ~30s。故封顶 48B。
            // 有线 / 网络 239B，经典蓝牙 96B，见 [ParamPckPolicy]。
            readSize: readSize,
            // 慢速串口是半双工：一次 ReadFile 的空中时间要算上行请求 +
            // 下行数据 + 模块重传，实测往返可达 1~2s，3s 超时会在链路
            // 偶尔抖一下时就判死整包。放宽到 6s，代价只是失败时多等一轮。
            requestTimeout: _isSlowSerialLink
                ? const Duration(seconds: 6)
                : _paramPckRequestTimeout,
            // BLE 上实测连 ResetSessions 都不回包（不是"慢"，是链路根本不送 FTP），
            // 所以不给 Open 放宽超时，越等越像卡死。
            openTimeout: _isSlowSerialLink
                ? const Duration(seconds: 6)
                : _paramPckRequestTimeout,
            // 2026-12-18：**所有 BLE** 都走客户端节奏的 [readFilePaced]
            // （一次只要一块，收一块再要下一块）。
            //   - iOS：通知吞吐 1~2KB/s，burst 推送 3.6KB/s 必溢出；
            //   - 安卓/Windows：现场 H743 推到 80% 左右模块缓冲也会打满，
            //     48B burst 同样停住；改客户端节奏后模块不再被灌爆。
            // window 固定 1：并发请求乱序会被 AP 的 token 游标当「往回读」
            // 回 EOF（12-01 window=4 三次全挂）。
            // 单块响应丢失由 [readFilePaced] 重开 session 从断点续传，
            // 不再整包从 0 重下（H743 包大，重下往往赶不上预算）。
            pipelined: _isBleConnection && !_isClassicBtTelemetryLink,
            pipelinedWindow: 1,
            onActivity: () {
              _paramPckLastActivityAt = DateTime.now();
            },
            onProgress: (message, progress) {
              // 会话作废（取消 / 断开 / 新一轮拉参）后不再改写 UI 状态。
              if (!sessionAlive()) return;
              // 看门狗计时：progress=-1 是「Open 中」，回 0 表示已进入读取，
              // 之后只有百分比真正前进才算有进度（重复回调不能续命）。
              if (progress >= 0) {
                _paramPckReadingStartedAt ??= DateTime.now();
              }
              final next = progress.clamp(-1, 100);
              if (next > _paramPckLastPercent) {
                _paramPckLastPercent = next;
                _paramPckLastProgressAt = DateTime.now();
              }
              if (next == _ftpParamDownloadPercent) return;
              _ftpParamDownloadPercent = next;
              _throttleParamLoadNotifyListeners();
            },
          );
          if (packed == null || packed.isEmpty) {
            lastStage = 'download';
            lastError = 'param.pck 未取到（第 $attempt 次）';
            debugPrint('⚠️ [参数列表-MAVFTP] $lastError');
            // 看门狗判定停滞：有线按现场口径直接切；BLE 读到过字节则
            // 继续下一档更小读块（readSizeTiers）重试，不把可自愈的停滞
            // 直接判成整包失败。
            if (_paramPckAbortedByWatchdog &&
                _shouldGiveUpAfterWatchdog(link)) {
              break;
            }
            // 「一个字节都没拿到」= 这条慢链路不送 FTP（实测 BLE 连
            // ResetSessions 都不回）。但若还有更小读块没试过（Windows win_ble
            // 报不出 MTU 时是 48→32→24），先降级再判死，避免误杀能跑的链路。
            if (ParamPckPolicy.givesUpWithoutBytes(link) &&
                _lastParamPckBytes == null &&
                attempt >= readSizeTiers.length) {
              debugPrint('⏭️ [参数列表-MAVFTP] ${link.name} 无任何 FTP 回包，跳过重试');
              break;
            }
            continue;
          }

          // 先解码再判断「重复内容」：虚拟文件会在尾部留占位零，
          // 多出来的零字节不影响解码，提前判死会把可用的包丢掉。
          final identicalToLast = sameParamPckPayload(_lastParamPckBytes, packed);
          _lastParamPckBytes = packed;

          lastStage = 'decode';
          final List<ArduPilotPackedParam> decoded;
          try {
            decoded = ArduPilotPackedParamFile.decode(packed);
          } catch (e) {
            if (identicalToLast) {
              debugPrint('⚠️ [参数列表-MAVFTP] 重复收到相同内容且解码失败，'
                  '判定为格式不兼容，停止重试');
              lastError = e;
              break;
            }
            rethrow;
          }
          if (decoded.length < _minPlausibleFullParamCount) {
            throw FormatException(
              'param.pck contains only ${decoded.length} items',
            );
          }
          if (!sessionAlive()) return;

          // 解码成功：整份参数一次性写入，不逐条等 PARAM_VALUE。
          final receivedAt = DateTime.now();
          _parameters.clear();
          _parameterTypes.clear();
          _receivedParamIndices.clear();
          for (var index = 0; index < decoded.length; index++) {
            final param = decoded[index];
            _parameters[param.name] = param.value;
            _parameterTypes[param.name] = param.mavParamType;
            _receivedParamIndices.add(index);
            parameterContext.parameters.put(
              componentId: targetComponent,
              paramId: param.name,
              value: param.value,
              type: param.mavParamType,
              count: decoded.length,
              index: index,
              generation: parameterContext.generation,
              receivedAt: receivedAt,
            );
          }
          _parameterCount = decoded.length;
          _parameterLoaded = decoded.length;
          _lastParamReceivedTime = receivedAt;
          _lastParamProgressTime = receivedAt;
          debugPrint(
              '✅ [参数列表-MAVFTP] param.pck 解码完成: ${decoded.length} 个');
          unawaited(BleBulkDownloadMemory.remember(
            _paramPckDeviceName,
            true,
          ));
          BleTimeline.mark('params_done', extra: {
            'source': 'mavftp',
            'count': decoded.length,
            'bytes': packed.length,
          });
          _ftpRetryNote = null;
          _stopParamPckWatchdog();
          _onParameterLoadComplete();
          return;
        } catch (error) {
          lastError = error;
          debugPrint(
            '⚠️ [参数列表-MAVFTP] 第 $attempt/$_paramPckMaxFetchAttempts 次失败'
            '（$lastStage，${_lastParamPckBytes?.length ?? 0} 字节）: $error',
          );
          // 看门狗中止：有线首次即切；BLE 若读到过字节，继续下一档读块
          // 重开重试（见 [_shouldGiveUpAfterWatchdog]），只有读到过字节
          // 也被判死或零字节才回退逐条。
          if (_paramPckAbortedByWatchdog) {
            lastStage = 'download';
            lastError = '整包进度停滞，看门狗主动中止（第 $attempt 次）';
            if (_shouldGiveUpAfterWatchdog(link)) break;
            debugPrint('🔁 [参数列表-MAVFTP] 看门狗中止第 $attempt 次，'
                '读到过 ${_paramPckLastPercent}%，换更小读块重试');
          }
          // 「一个字节都没拿到」的超时 = 这条慢链路不送 FTP（实测 BLE 连
          // ResetSessions 都不回）。同样先降级读块，最后一档才判死。
          if (ParamPckPolicy.givesUpWithoutBytes(link) &&
              _lastParamPckBytes == null &&
              attempt >= readSizeTiers.length) {
            debugPrint('⏭️ [参数列表-MAVFTP] ${link.name} 无任何 FTP 回包，跳过重试');
            break;
          }
        }
      }

      _stopParamPckWatchdog();

      // 只有「一个字节都没拿到」才记忆为不支持（链路不送 FTP）。
      // 解码失败/丢包属于偶发，不写记忆，避免把能用的链路永久降级。
      if (link != ParamPckLink.wired && _lastParamPckBytes == null) {
        unawaited(BleBulkDownloadMemory.remember(
          _paramPckDeviceName,
          false,
        ));
      }
      final label =
          lastStage == 'decode' ? '参数文件解码失败' : '参数文件下载失败';
      await fallback('$label：${compactParamPckError(lastError)}');
    } catch (error) {
      await fallback('快速路径异常：${compactParamPckError(error)}');
    }
  }

  /// 检查参数加载超时
  /// 参考：AGC/android工程 MainActivity.java 第3781-3790行
  /// 修复：改进超时判断逻辑，基于实际存储的参数数量变化，避免过早完成
  void _checkParamLoadTimeout() {
    if (!_isLoadingParameters) return;

    final now = DateTime.now();
    // 只用「新 index」更新时间；重复 PARAM_VALUE 会刷新 _lastParamReceivedTime，不能用作停滞判断。
    final progressAnchor = _lastParamProgressTime;
    if (progressAnchor != null) {
      final timeSinceLastProgress = now.difference(progressAnchor);
      final indexCount = _receivedParamIndices.length;
      final currentStoredCount = indexCount > _parameters.length
          ? indexCount
          : _parameters.length;
      final effectiveCount = _parameterCount > 0 && _parameterCount <= 5000
          ? _parameterCount
          : null;

      // 如果参数总数有效，且 index 已收齐，进入补洞/完成
      if (effectiveCount != null &&
          _receivedParamIndices.length >= effectiveCount) {
        debugPrint(
          '✅ [参数完成] index 已收齐 ${_receivedParamIndices.length}/$effectiveCount',
        );
        _tryCompleteOrStartBleGapFill();
        return;
      }
      if (effectiveCount != null && currentStoredCount >= effectiveCount) {
        debugPrint(
          '✅ [参数完成] 存储数达到总数 $currentStoredCount/$effectiveCount，检查 index',
        );
        _tryCompleteOrStartBleGapFill();
        return;
      }

      // 检测参数是否还在增长（关键修复：避免过早完成）
      bool isParamStillGrowing = false;

      if (_lastParamCountCheckTime != null) {
        final timeSinceLastCheck = now.difference(_lastParamCountCheckTime!);
        // 如果距离上次检查超过2秒，比较参数数量
        if (timeSinceLastCheck.inSeconds >= 2) {
          if (currentStoredCount > _lastStoredParamCount) {
            // 参数数量还在增长，继续等待
            isParamStillGrowing = true;
            debugPrint(
              '📈 [参数增长] 2秒内参数从$_lastStoredParamCount增长到$currentStoredCount，继续等待',
            );
          }
          // 更新检查时间和数量
          _lastParamCountCheckTime = now;
          _lastStoredParamCount = currentStoredCount;
        } else {
          // 距离上次检查不到2秒，使用上次的判断结果
          // 如果上次检查时参数还在增长，且距离现在不到5秒，认为还在增长
          if (currentStoredCount > _lastStoredParamCount) {
            isParamStillGrowing = true;
          }
        }
      } else {
        // 第一次检查，记录当前状态
        _lastParamCountCheckTime = now;
        _lastStoredParamCount = currentStoredCount;
      }

      // 如果参数总数无效，使用更长的超时时间，并检查参数是否还在增长
      // BLE 链路较慢，使用更长“无新参数”超时，避免过早结束导致加载不完整
      final isBleConnection =
          _connectionService.currentType == ConnectionType.bluetooth &&
          !_connectionService.isClassicBluetooth;
      final earlyUsbStall =
          _isUsbConnection &&
          effectiveCount != null &&
          effectiveCount > 0 &&
          currentStoredCount / effectiveCount < 0.05;
      final timeoutSeconds = effectiveCount != null
          ? (isBleConnection ? 5 : (earlyUsbStall ? 2 : 3))
          : (isParamStillGrowing
                ? (isBleConnection ? 12 : 10)
                : (isBleConnection ? 8 : 5));

      // 如果超时且参数数量不再增长，认为加载完成
      if (timeSinceLastProgress.inSeconds > timeoutSeconds) {
        if (currentStoredCount > 0) {
          // 如果参数还在增长，继续等待
          if (isParamStillGrowing) {
            debugPrint(
              '⏳ [参数超时] 超时${timeSinceLastProgress.inSeconds}秒，但参数还在增长（$currentStoredCount个），继续等待',
            );
            _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
              _checkParamLoadTimeout();
            });
            return;
          }

          // 如果参数不再增长，判断是否完成
          // 已知总数且未收齐时：不按「≥200」误判完成，继续等待或 BLE 补拉
          if (effectiveCount != null && currentStoredCount < effectiveCount) {
            final elapsed = _paramLoadStartTime != null
                ? DateTime.now().difference(_paramLoadStartTime!).inSeconds
                : 0;
            // 部分链路 LIST 洪峰后常卡在 ~98%，
            // 原逻辑 >75% 不再补 LIST、且需等满 90s 才 index 补洞 → 界面长期停在加载。
            final highWater = indexCount >= (effectiveCount * 0.92).floor();
            final midWaterBle = _isBleConnection &&
                indexCount >= (effectiveCount * 0.35).floor();
            final tailGap = effectiveCount - indexCount;
            if (highWater &&
                tailGap > 0 &&
                tailGap <= 48 &&
                timeSinceLastProgress.inSeconds >= 1 &&
                _bleGapFillTimer == null &&
                (_isLocalRadioParamLink ||
                    _isBleConnection ||
                    _isClassicBtTelemetryLink)) {
              debugPrint(
                '📋 [参数尾包] index $indexCount/$effectiveCount 缺 $tailGap，立即补 READ',
              );
              _tryCompleteOrStartBleGapFill();
              _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
                _checkParamLoadTimeout();
              });
              return;
            }
            if ((highWater || midWaterBle) &&
                timeSinceLastProgress.inSeconds >= 2 &&
                _bleGapFillTimer == null &&
                (_isLocalRadioParamLink ||
                    _isBleConnection ||
                    _isClassicBtTelemetryLink)) {
              debugPrint(
                '📋 [参数高水位停滞] $currentStoredCount/$effectiveCount，提前按 index 补拉',
              );
              _tryCompleteOrStartBleGapFill();
              _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
                _checkParamLoadTimeout();
              });
              return;
            }
            final canRetryByCooldown =
                !_isDtuCloudLink &&
                (_lastParamStallRetryTime == null ||
                    now.difference(_lastParamStallRetryTime!).inSeconds >=
                        _paramStallRetryCooldownSeconds);
            final canRetryByQuota =
                _paramStallRetryCount < _paramStallRetryMaxCount &&
                currentStoredCount / effectiveCount < 0.75;
            if (canRetryByCooldown && canRetryByQuota) {
              final (targetSystem, targetComponent) =
                  _mavlinkParamCommandTarget();
              if (_paramLoadLockedSystemId > 0 &&
                  _paramLoadLockedComponentId != 1) {
                _paramLoadLockedComponentId = 1;
                debugPrint(
                  '🔧 [参数停滞] 修正拉参锁定 component → 1（原 $_paramLoadLockedComponentId）',
                );
              }
              _lastParamStallRetryTime = now;
              _paramStallRetryCount += 1;
              debugPrint(
                '🔁 [参数停滞] ${timeSinceLastProgress.inSeconds}秒无进展，已存$currentStoredCount/$effectiveCount，补发 PARAM_REQUEST_LIST（${_paramStallRetryCount}/$_paramStallRetryMaxCount）',
              );
              MavlinkCommandBuilder.requestParamList(
                _connectionService,
                targetSystem,
                targetComponent == 1 ? targetComponent : 1,
              );
            } else if (_isBleConnection &&
                _bleGapFillTimer == null &&
                timeSinceLastProgress.inSeconds >= 5 &&
                (_paramStallRetryCount >= _paramStallRetryMaxCount ||
                    currentStoredCount / effectiveCount >= 0.35)) {
              // LIST 洪峰在 BLE 上常半途静默（实测 ~40%）；勿空等到 90s/断连，改 index 补洞。
              debugPrint(
                '📋 [参数BLE停滞] $currentStoredCount/$effectiveCount，LIST 无效后改 index 补拉',
              );
              _tryCompleteOrStartBleGapFill();
            }
            if (elapsed >= _paramLoadMaxWaitSeconds) {
              debugPrint(
                '📊 [参数超时] 已等待${elapsed}秒（上限$_paramLoadMaxWaitSeconds秒），已存$currentStoredCount/$effectiveCount，结束加载',
              );
              _tryCompleteOrStartBleGapFill();
              return;
            }
            _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
              _checkParamLoadTimeout();
            });
            return;
          }
          // 无有效总数或已收齐：按原逻辑用 ≥200 或比例判断完成。
          // 但若参数少得不合理（如只剩 STAT_RUNTIME 一个），绝不能按比例判完成。
          final elapsedSinceStart = _paramLoadStartTime != null
              ? DateTime.now().difference(_paramLoadStartTime!).inSeconds
              : 0;
          if (currentStoredCount < _minPlausibleFullParamCount) {
            final canRetryByCooldown =
                !_isDtuCloudLink &&
                (_lastParamStallRetryTime == null ||
                    now.difference(_lastParamStallRetryTime!).inSeconds >=
                        _paramStallRetryCooldownSeconds);
            final canRetryByQuota =
                _paramStallRetryCount < _paramStallRetryMaxCount;
            if (canRetryByCooldown && canRetryByQuota) {
              final (targetSystem, targetComponent) =
                  resolveMavlinkAutopilotCommandTarget();
              _lastParamStallRetryTime = now;
              _paramStallRetryCount += 1;
              debugPrint(
                '🔁 [参数停滞] 仅收到 $currentStoredCount 个参数（疑似过滤/中继污染），改用飞控目标 $targetSystem/$targetComponent 补发 PARAM_REQUEST_LIST（${_paramStallRetryCount}/$_paramStallRetryMaxCount）',
              );
              MavlinkCommandBuilder.requestParamList(
                _connectionService,
                targetSystem,
                targetComponent,
              );
            }
            if (elapsedSinceStart >= _paramLoadMaxWaitSeconds) {
              // 超时仍不足：强制重新全量拉参，禁止把「只有 1 个参数」标为完成
              debugPrint(
                '⚠️ [参数超时] 已等待${elapsedSinceStart}s 仍仅 $currentStoredCount 个参数，强制重新全量拉参',
              );
              _forceResetParameterLoadStateOnly();
              requestParameterList(force: true);
              return;
            }
            _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
              _checkParamLoadTimeout();
            });
            return;
          }
          final ratio = _parameterLoaded > 0
              ? (currentStoredCount / _parameterLoaded)
              : 0.0;
          if (currentStoredCount >= 200 ||
              (ratio > 0.15 && _parameterLoaded < currentStoredCount * 3)) {
            debugPrint(
              '📊 [参数超时] 超时${timeSinceLastProgress.inSeconds}秒，已存储$currentStoredCount个参数，消息计数$_parameterLoaded，比例${(ratio * 100).toStringAsFixed(1)}%，判断完成',
            );
            _tryCompleteOrStartBleGapFill();
            return;
          } else {
            debugPrint(
              '⏳ [参数超时] 超时${timeSinceLastProgress.inSeconds}秒，但参数数量($currentStoredCount)或比例(${(ratio * 100).toStringAsFixed(1)}%)异常，继续等待',
            );
            _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
              _checkParamLoadTimeout();
            });
            return;
          }
        } else {
          // 如果还没有存储任何参数，继续等待
          _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
            _checkParamLoadTimeout();
          });
          return;
        }
      }

      // 继续检查（每秒检查一次）
      _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
        _checkParamLoadTimeout();
      });
    } else {
      // 尚未收到任何 PARAM：若长时间仍无数据，结束「加载中」避免 UI 永远 0% 且无法点刷新
      final started = _paramLoadStartTime;
      if (started != null &&
          DateTime.now().difference(started) > const Duration(seconds: 35)) {
        debugPrint('⏰ [参数超时] 超过35秒未收到任何参数，结束加载态（请使用「刷新参数」或检查 USB/链路）');
        _forceResetParameterLoadStateOnly();
        _alertService.addAlert(4, AppText.ui('参数未加载：链路可能异常，请点击「刷新参数」或重新插拔 USB'), 'SYSTEM');
        notifyListeners();
        return;
      }
      _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
        _checkParamLoadTimeout();
      });
    }
  }

  /// 在即将完成时检查：若为 BLE/USB 且存在缺失 index，则先按 index 定向补拉，否则直接完成
  void _tryCompleteOrStartBleGapFill() {
    if (!_isLoadingParameters) return;
    // 已经在补拉中：不要重复进入（否则 elapsed=90s 等路径会把轮次/计时重置，
    // 补拉阶段永远到不了截止时间 —— 用户又看到卡在 83%）。
    if (_bleGapFillTimer != null) return;
    // 防御：真实飞控全量参数绝不会只有几个；禁止把「仅 STAT_RUNTIME」标为完成
    if (_parameters.length < _minPlausibleFullParamCount) {
      debugPrint(
        '⏸️ [参数完成] 拒绝过早完成：仅 ${_parameters.length} 个参数（<$_minPlausibleFullParamCount）',
      );
      final (targetSystem, targetComponent) =
          resolveMavlinkAutopilotCommandTarget();
      if (targetSystem > 0 && targetComponent > 0 && !_isDtuCloudLink) {
        MavlinkCommandBuilder.requestParamList(
          _connectionService,
          targetSystem,
          targetComponent,
        );
      }
      _paramLoadTimeoutTimer?.cancel();
      _paramLoadTimeoutTimer = Timer(const Duration(seconds: 1), () {
        _checkParamLoadTimeout();
      });
      return;
    }
    final effectiveCount = _parameterCount > 0 && _parameterCount <= 5000
        ? _parameterCount
        : null;
    final missing = effectiveCount != null
        ? _computeMissingParamIndices(effectiveCount)
        : <int>[];
    if (effectiveCount == null || missing.isEmpty) {
      _onParameterLoadComplete();
      return;
    }
    if (_parameters.length >= effectiveCount &&
        _receivedParamIndices.length >= effectiveCount) {
      _onParameterLoadComplete();
      return;
    }
    // 经典蓝牙 SPP（如 WYNH-MLRS-SPP、思翼 FM30 桥接）也是丢包链路，
    // 之前丢包后直接“部分完成”，参数永远补不齐（表现为“一个一个蹦、然后卡住”）。
    // 这里与 BLE/USB 一样启用按 index 补拉，对齐 Mission Planner 的逐 index 补请求。
    final enableGapFill =
        _isLocalRadioParamLink || _isBleConnection || _isClassicBtTelemetryLink;
    if (!enableGapFill) {
      _onParameterLoadComplete();
      return;
    }
    if (missing.isEmpty) {
      _onParameterLoadComplete();
      return;
    }
    final link = _isUsbConnection
        ? 'USB'
        : (_isClassicBtTelemetryLink ? 'SPP' : 'BLE');
    debugPrint('📋 [参数-$link补拉] 缺失 ${missing.length} 个参数，按 index 补拉');
    _startBleParamGapFill(missing, effectiveCount);
  }

  List<int> _computeMissingParamIndices(int effectiveCount) {
    final missing = <int>[];
    for (int i = 0; i < effectiveCount; i++) {
      if (!_receivedParamIndices.contains(i)) missing.add(i);
    }
    return missing;
  }

  void _startBleParamGapFill(
    List<int> missingIndices,
    int effectiveCount, {
    int round = 1,
  }) {
    if (round <= 1) {
      _bleGapFillDeadline = DateTime.now().add(_bleGapFillPhaseBudget);
    }
    final isUsb = _isUsbConnection;
    final isClassicSpp = _isClassicBtTelemetryLink;
    final link = isUsb ? 'USB' : (isClassicSpp ? 'SPP' : 'BLE');
    final lowBaudUsb = isUsb && _isLowBaudUsbForParamLoading;
    final maxRounds = _isAppleBleConnection ? 16 : 12;
    final dynamicBleRequestBudget =
        (missingIndices.length * (_isAppleBleConnection ? 2.2 : 1.4))
            .ceil()
            .clamp(60, _isAppleBleConnection ? 1800 : _bleGapFillMaxRequests);
    final gapFillMaxRequests = isUsb
        ? _usbGapFillMaxRequests
        : dynamicBleRequestBudget;
    final gapFillTimeoutSeconds = isUsb
        ? (lowBaudUsb ? 30 : _usbGapFillTimeoutSeconds)
        : _bleGapFillTimeoutSeconds;
    // Windows 经典蓝牙 RFCOMM 对突发写更敏感：批间隔拉大，降低 TX 反压。
    final gapFillIntervalMs = isUsb
        ? (lowBaudUsb ? 40 : _usbGapFillIntervalMs)
        : (isClassicSpp ? 180 : _bleGapFillIntervalMs);
    if (lowBaudUsb) {
      final baud = _connectionService.currentUsbBaudrate;
      debugPrint(
        '📋 [参数-$link补拉] 低波特率策略启用(baud=${baud ?? "未知"}): interval=${gapFillIntervalMs}ms timeout=${gapFillTimeoutSeconds}s',
      );
    }
    _bleGapFillMissingIndices = missingIndices;
    _bleGapFillNextIndex = 0;
    _bleGapFillRequestCount = 0;
    _bleGapFillTimer?.cancel();

    _recordParamLoadEvent('gap_fill_round_start');
    _recordParamLoadEvent('gap_fill_missing_indices', missingIndices.length);
    debugPrint(
      '📋 [参数-$link补拉] 第 $round/$maxRounds 轮，缺失 ${missingIndices.length} 个，interval=${gapFillIntervalMs}ms limit=$gapFillMaxRequests',
    );

    if (missingIndices.length <= 64 &&
        (_isLocalRadioParamLink || _isClassicBtTelemetryLink)) {
      _paramBackgroundGapFill = true;
      _recoverRealtimeStreams('gap_fill_background');
      debugPrint('📋 [参数-$link补拉] 尾洞后台：恢复实时流，模式/GPS 不再长时间阻塞');
    }

    void finishRoundOrComplete(String reason) {
      final missing = _computeMissingParamIndices(effectiveCount);
      if (missing.isEmpty ||
          _receivedParamIndices.length >= effectiveCount ||
          _parameters.length >= effectiveCount) {
        debugPrint('📋 [参数-$link补拉] $reason 后已收齐，结束补拉');
        _onParameterLoadComplete();
        return;
      }
      final deadlineHit = _bleGapFillDeadline != null &&
          DateTime.now().isAfter(_bleGapFillDeadline!);
      if (round < maxRounds && !deadlineHit) {
        debugPrint(
          '📋 [参数-$link补拉] $reason 后仍缺失 ${missing.length} 个，准备第 ${round + 1} 轮',
        );
        _bleGapFillTimer = Timer(
          Duration(milliseconds: _isAppleBleConnection ? 600 : 250),
          () =>
              _startBleParamGapFill(missing, effectiveCount, round: round + 1),
        );
        return;
      }
      if (deadlineHit) {
        // 阶段预算到点：不再一轮一轮磨。先让 UI 完成加载（用户要的是
        // 「能完成、不卡死」），剩余的缺失交给后台补拉慢慢补。
        debugPrint(
          '📋 [参数-$link补拉] 超过阶段预算（${_bleGapFillPhaseBudget.inSeconds}s），'
          '仍缺失 ${missing.length} 个 → 先完成加载，剩余转后台补拉',
        );
        _recordParamLoadEvent('gap_fill_phase_budget', missing.length);
        _onParameterLoadComplete();
        _startBackgroundParamGapFill(effectiveCount);
        return;
      }
      debugPrint(
        '📋 [参数-$link补拉] $reason 后仍缺失 ${missing.length} 个，达到最大轮次，按部分完成处理',
      );
      _recordParamLoadEvent('gap_fill_remaining_missing', missing.length);
      _onParameterLoadComplete();
      _startBackgroundParamGapFill(effectiveCount);
    }

    void scheduleNext() {
      if (!_connectionService.isConnected || !_isLoadingParameters) {
        _bleGapFillTimer = null;
        _onParameterLoadComplete();
        return;
      }
      if (_receivedParamIndices.length >= effectiveCount ||
          _parameters.length >= effectiveCount) {
        debugPrint('📋 [参数-$link补拉] 已收齐，结束补拉');
        _bleGapFillTimer = null;
        _onParameterLoadComplete();
        return;
      }
      if (_bleGapFillDeadline != null &&
          DateTime.now().isAfter(_bleGapFillDeadline!)) {
        // 硬截止：即使还有请求没发完 / 对端不回包，也绝不让界面停在
        // 83% 等到 45~60s 的超时或十几轮重试。
        _bleGapFillTimer = null;
        debugPrint(
          '📋 [参数-$link补拉] 超过阶段预算（${_bleGapFillPhaseBudget.inSeconds}s，'
          '已发 $_bleGapFillRequestCount 次），先完成加载，剩余缺失转后台补拉',
        );
        _recordParamLoadEvent('gap_fill_phase_budget', _bleGapFillMissingIndices.length);
        _onParameterLoadComplete();
        _startBackgroundParamGapFill(effectiveCount);
        return;
      }
      if (_bleGapFillRequestCount >= gapFillMaxRequests) {
        debugPrint('📋 [参数-$link补拉] 已达本轮请求上限 $gapFillMaxRequests');
        _bleGapFillTimer = null;
        finishRoundOrComplete(AppText.ui('请求上限'));
        return;
      }
      if (_lastParamReceivedTime != null &&
          DateTime.now().difference(_lastParamReceivedTime!).inSeconds >=
              gapFillTimeoutSeconds) {
        debugPrint('📋 [参数-$link补拉] ${gapFillTimeoutSeconds}秒内无新参数');
        _bleGapFillTimer = null;
        finishRoundOrComplete(AppText.ui('超时'));
        return;
      }
      if (_bleGapFillNextIndex >= _bleGapFillMissingIndices.length) {
        _bleGapFillTimer = null;
        finishRoundOrComplete(AppText.ui('本轮完成'));
        return;
      }
      final (targetSystem, targetComponent) = _mavlinkParamCommandTarget();
      var sent = 0;
      // Windows BLE UART 对突发写很敏感：单批过多会拖死 WriteValue / 丢 notify。
      final batchLimit = isClassicSpp ? 3 : (_isBleConnection ? 2 : 10);
      while (sent < batchLimit &&
          _bleGapFillNextIndex < _bleGapFillMissingIndices.length &&
          _bleGapFillRequestCount < gapFillMaxRequests) {
        final paramIndex = _bleGapFillMissingIndices[_bleGapFillNextIndex++];
        MavlinkCommandBuilder.requestParamRead(
          _connectionService,
          targetSystem > 0 ? targetSystem : 1,
          targetComponent > 0 ? targetComponent : 1,
          '',
          paramIndex,
        );
        _bleGapFillRequestCount++;
        sent++;
        _recordParamLoadEvent('gap_fill_request_read');
      }
      // 批间隔：旧代码 BLE 分支写 160ms 又被 .clamp(200,1000) 强制抬到
      // 200ms，每批只发 2 个请求 → 实测 10 个/秒，12KB 参数要 18 秒，
      // 整个连接初期姿态只有 1~2Hz（拉参期全停数据流）。
      // 飞控响应远快于 200ms（BLE 模块 ~1.2KB/s 才是瓶颈），这里改成
      // 120ms + 下限 60ms，批大小仍保持 2（避免突发写拖死模块）：
      // 2 请求/120ms ≈ 17 请求/s × 50B ≈ 0.85KB/s，留余量给姿态帧。
      // 预期拉参 18s → 10~12s，姿态卡顿窗口明显缩短。
      final batchPause = missingIndices.length <= 24 && isUsb
          ? Duration(milliseconds: gapFillIntervalMs.clamp(40, 200))
          : Duration(
              milliseconds: (_isBleConnection ? 120 : gapFillIntervalMs)
                  .clamp(60, 1000),
            );
      _bleGapFillTimer = Timer(batchPause, scheduleNext);
    }

    scheduleNext();
  }

  void _startBackgroundParamGapFill(int effectiveCount) {
    _backgroundParamGapFillTimer?.cancel();
    var cursor = 0;
    void poll() {
      if (!_connectionService.isConnected) return;
      final missing = _computeMissingParamIndices(effectiveCount);
      if (missing.isEmpty) {
        notifyListeners();
        return;
      }
      final paramIndex = missing[cursor % missing.length];
      cursor++;
      final (targetSystem, targetComponent) = _mavlinkParamCommandTarget();
      MavlinkCommandBuilder.requestParamRead(
        _connectionService,
        targetSystem > 0 ? targetSystem : 1,
        targetComponent > 0 ? targetComponent : 1,
        '',
        paramIndex,
      );
      _backgroundParamGapFillTimer = Timer(
        const Duration(milliseconds: 700),
        poll,
      );
    }

    _backgroundParamGapFillTimer = Timer(
      const Duration(milliseconds: 700),
      poll,
    );
  }

  /// 参数加载完成回调
  /// 参考：AGC/android工程 MainActivity.java 第3866-3898行
  void _onParameterLoadComplete() {
    if (!_isLoadingParameters) return;

    _paramSyncStage = ParamSyncStage.idle;
    _ftpParamDownloadPercent = -1;
    _isLoadingParameters = false;
    _paramBackgroundGapFill = false;
    _paramLoadLockedSystemId = 0;
    _paramLoadLockedComponentId = 0;
    _bleGapFillTimer?.cancel();
    _bleGapFillTimer = null;
    _bleGapFillDeadline = null;
    _paramLoadUpdateTimer?.cancel();
    _paramLoadUpdateTimer = null;
    _hasPendingParamLoadUpdate = false;

    // 取消超时检查
    _paramLoadTimeoutTimer?.cancel();
    _paramLoadTimeoutTimer = null;

    // 关键修复：如果参数总数不合理，使用实际存储的参数数量
    final effectiveCount = _parameterCount > 0 && _parameterCount <= 5000
        ? _parameterCount
        : _parameters.length;
    // 修复：如果参数总数无效（65535/65536），使用实际存储数量，而不是消息计数器
    // 因为消息计数器可能会因为重复参数或错误值而很大
    final actualLoaded = effectiveCount > 0 && effectiveCount <= 5000
        ? _parameters
              .length // 参数总数有效时，使用实际存储数量
        : (_parameters.length > 0
              ? _parameters.length
              : _parameterLoaded.clamp(0, 5000)); // 参数总数无效时，优先使用实际存储数量
    final missingCount = effectiveCount > 0 && effectiveCount <= 5000
        ? _computeMissingParamIndices(effectiveCount).length
        : 0;
    final partialComplete = missingCount > 0;

    // 在报警信息框显示参数加载完成消息（绿色，INFO级别）
    // 参考：AGC/android工程 MainActivity.java 第3891-3894行
    final message = partialComplete
        ? '${AppText.ui('参数部分加载完成：已加载 ')}${actualLoaded}${'/'}${effectiveCount}${AppText.ui(' 个参数，缺失 ')}${missingCount}${AppText.ui(' 个，可点击刷新重试')}'
        : '${AppText.ui('参数加载完成：已成功加载 ')}${actualLoaded}${AppText.ui(' 个参数')}';
    _alertService.addAlert(partialComplete ? 4 : 6, message, 'SYSTEM');
    _recordParamLoadEvent(
      partialComplete ? 'completed_partial' : 'completed_full',
    );
    if (missingCount > 0) {
      _recordParamLoadEvent('completed_missing_count', missingCount);
    }
    final scenario = _paramLoadPerformanceScenario;
    if (scenario != null) {
      PerformanceMonitor().stopScenario(scenario);
    }

    // debugPrint('✅ [参数加载完成] 共 $actualLoaded 个参数，实际存储 ${_parameters.length} 个参数，总数=${effectiveCount > 0 ? effectiveCount : "未知"}');
    if (_paramDownloadStartAt != null) {
      final doneAt = DateTime.now();
      final totalMs = doneAt.difference(_paramDownloadStartAt!).inMilliseconds;
      final firstMs = _paramFirstValueAt == null
          ? -1
          : _paramFirstValueAt!
                .difference(_paramDownloadStartAt!)
                .inMilliseconds;
      final avgRate = totalMs > 0 ? (actualLoaded * 1000.0 / totalMs) : 0.0;
      debugPrint(
        '⏱️ [参数性能] 下载完成: total=${totalMs}ms first_param=${firstMs}ms loaded=$actualLoaded missing=$missingCount avg_rate=${avgRate.toStringAsFixed(1)}个/秒',
      );
    }
    _paramDownloadStartAt = null;
    _paramFirstValueAt = null;
    _paramLastRateLogAt = null;
    _paramRateSnapshotCount = 0;
    _lastParamLoadCompleteTime = DateTime.now();
    if (_isDtuCloudLink && _parameters.length >= _minPlausibleFullParamCount) {
      _dtuFullParameterCacheReady = true;
      debugPrint('✅ [4G数传] 全量拉参完成，子页将直接使用缓存（${_parameters.length} 个参数）');
    }

    // 如果实际存储的参数数量与预期不符，记录警告
    if (effectiveCount > 0 && _parameters.length < effectiveCount * 0.8) {
      // debugPrint('⚠️ [参数加载警告] 实际存储参数数量(${_parameters.length})少于预期数量($effectiveCount)的80%');
    }

    // 立即通知 UI，并马上恢复 HUD 数据流（原 500ms 延迟会导致「参数完成但 HUD 仍卡」）
    notifyListeners();
    if (_connectionService.isConnected) {
      _recoverRealtimeStreams('complete_immediate');
    }

    // SR1/分级流率与多轮兜底仍略延后，避免与 PARAM 尾包抢带宽
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!_connectionService.isConnected) return;

      if (_usesConstrainedTelemetryStream) {
        final rateHz = _effectiveConstrainedStreamHz.toInt();
        debugPrint(
          '🔄 [参数加载完成] ${_isDtuCloudLink ? "4G数传" : "BLE"}：恢复 ${rateHz}Hz 数据流并配置 SR1+ 分级流率',
        );
        // 受限链路（BLE/SPP/4G）不下发 REQUEST_DATA_STREAM(ALL)：它会把飞控
        // 所有流重算成同一速率，并覆盖 511 配置。流率完全由下面的
        // _checkAndSetStreamRateParametersForActivePort 用消息预算接管。
        final budgetKind = _linkKind;
        final budgetConstrained =
            budgetKind == LinkKind.ble ||
            budgetKind == LinkKind.spp ||
            budgetKind == LinkKind.dtuCloud;
        if (!budgetConstrained) {
          _requestDataStreamsAtHz(rateHz);
        }
        Future.delayed(const Duration(milliseconds: 500), () {
          if (_connectionService.isConnected && _hasReceivedHeartbeat) {
            // 拉参期间下发的是极简预算（1Hz×3 条），这里必须 force 恢复。
            _checkAndSetStreamRateParametersForActivePort();
          }
        });
        Future.delayed(const Duration(milliseconds: 1200), () {
          _drainDeferredLinkRequestsAfterParamLoad();
        });
        return;
      }

      debugPrint('🔄 [参数加载完成] 启动多轮实时流恢复（目标 ATTITUDE 50Hz）');
      Future.delayed(const Duration(milliseconds: 350), () {
        _recoverRealtimeStreams('retry_350ms');
      });
      Future.delayed(const Duration(milliseconds: 1200), () {
        _recoverRealtimeStreams('retry_1200ms');
      });
      Future.delayed(const Duration(milliseconds: 2600), () {
        _recoverRealtimeStreams('retry_2600ms');
      });

      // 参数加载完成后，立即检查并设置 SRx 关键数据流参数（ATTITUDE/RC/GPS/SYS_STATUS）
      Future.delayed(const Duration(milliseconds: 500), () {
        if (_connectionService.isConnected && _hasReceivedHeartbeat) {
          _checkAndSetStreamRateParametersForActivePort();
        }
      });
      Future.delayed(const Duration(seconds: 3), () {
        if (_connectionService.isConnected && _hasReceivedHeartbeat) {
          _checkAndSetStreamRateParametersForActivePort();
        }
      });

      Future.delayed(const Duration(milliseconds: 1200), () {
        _drainDeferredLinkRequestsAfterParamLoad();
      });

      _schedulePostParamRealtimeWatchdog();
    });
  }

  void _recoverRealtimeStreams(String phase) {
    if (!_connectionService.isConnected) return;
    // 慢速串口一律用 511 恢复：下面任何一条分支（尤其是最后的
    // _requestDataStreamsImmediately）都会发 REQUEST_DATA_STREAM(ALL, 50)，
    // 在 57600 数传上等于把链路再次灌满。用户手动限速由
    // _resolveStreamBudget 的 override 带入，不需要单独分支。
    if (_isSlowSerialLink) {
      debugPrint('🔁 [实时流恢复] 慢速串口 phase=$phase，按 511 预算重发');
      _applyStreamBudget(force: true);
      return;
    }
    if (_usesConstrainedTelemetryStream) {
      // 安卓 BLE / Windows 拉参结束后走消息预算（511），不发
      // REQUEST_DATA_STREAM。后者会把全部流拉成同一个速率，并冲掉
      // 511 已经关掉的 RAW_IMU 等杂项。iOS MTU 只有 185、排水 1~2KB/s，
      // 拉参期又把姿态关掉了，这里若按 20Hz 把所有流一起打开，
      // 模块缓冲会堆出大约 1 秒延迟。预算表里姿态仍是 20Hz，其余 0~2Hz。
      debugPrint(
        '🔁 [实时流恢复] ${_isDtuCloudLink ? "4G数传" : "BLE"} phase=$phase，按 511 预算恢复',
      );
      _applyStreamBudget(force: true);
      return;
    }
    if (_isMavlinkRemoteGuestLink) {
      final rateHz = _remoteAssistStreamHz.toInt();
      debugPrint('🔁 [实时流恢复] 远程协助 phase=$phase，${rateHz}Hz');
      _requestDataStreamsAtHz(rateHz);
      _requestAttitudeMessageIntervalAtHz(_remoteAssistStreamHz);
      return;
    }
    // 用户手动限速：按目标频率恢复，不再 50Hz 三连发。
    if (_isUserLimitedStreamRate) {
      final rateHz = _resolveRequestStreamHz();
      debugPrint('🔁 [实时流恢复] 用户限速 phase=$phase，${rateHz}Hz');
      _requestDataStreamsAtHz(rateHz);
      _requestAttitudeMessageIntervalAtHz(rateHz.toDouble());
      if (_hasReceivedHeartbeat && !_isLoadingParameters) {
        _checkAndSetStreamRateParametersForActivePort();
      }
      return;
    }
    debugPrint('🔁 [实时流恢复] phase=$phase');
    _requestDataStreamsImmediately();
    _requestAttitudeMessageInterval();
    _requestRcChannelsMessageInterval();
    _requestServoOutputRawMessageInterval();
  }

  void _schedulePostParamRealtimeWatchdog() {
    if (_isLowBandwidthGuestLink) return;
    // 用户手动限速时，低频是预期行为，不触发“偏低”兜底恢复。
    if (_isUserLimitedStreamRate) return;
    _postParamRealtimeWatchdogTimer?.cancel();
    _postParamRealtimeWatchdogTimer = Timer(const Duration(seconds: 10), () {
      if (!_connectionService.isConnected || _isLoadingParameters) return;
      final hz = _currentAttitudeFrequencyHz();
      if (hz >= 10.0) {
        debugPrint('✅ [实时流兜底] 参数加载后姿态频率正常: ${hz.toStringAsFixed(2)}Hz');
        return;
      }
      debugPrint(
        '⚠️ [实时流兜底] 参数加载后10秒姿态频率偏低: ${hz.toStringAsFixed(2)}Hz，自动触发二次恢复',
      );
      _recoverRealtimeStreams('post_param_watchdog_10s');
      Future.delayed(const Duration(seconds: 3), () {
        if (_connectionService.isConnected && !_isLoadingParameters) {
          _recoverRealtimeStreams('post_param_watchdog_13s');
        }
      });
    });
  }

  double _currentAttitudeFrequencyHz() {
    if (_attitudeMessageStartTime == null || _attitudeMessageCount <= 0) {
      return _attitudeMessageFrequency;
    }
    final elapsed = DateTime.now().difference(_attitudeMessageStartTime!);
    if (elapsed.inMilliseconds <= 0) {
      return _attitudeMessageFrequency;
    }
    return _attitudeMessageCount * 1000.0 / elapsed.inMilliseconds;
  }

  void _startAdaptiveRealtimeRecovery() {
    _adaptiveRealtimeRecoveryTimer?.cancel();
    _adaptiveRealtimeRecoveryTimer = Timer.periodic(const Duration(seconds: 8), (
      _,
    ) {
      if (!_connectionService.isConnected) return;
      // 日志下载期间 ATTITUDE 本就低频（飞控优先推 LOG_DATA），不要再补发数据流，
      // 否则与 LOG_DATA / 补洞请求争抢链路，拖慢下载且增加解析负载。
      if (FlightLogTransferGuard.isActive) return;
      // 整包拉参期间链路已经被 FTP 占满。这时姿态频率掉到 3Hz 以下是正常的，
      // 再补发 SET_MESSAGE_INTERVAL(511) 会让飞控回一串 PARAM_VALUE，
      // 和 param.pck 的回包抢 iOS 上只有 1~2KB/s 的 BLE。真机日志里
      // 流水线读断在 offset=1920 的前一刻，正好插着这一次「补发流恢复」。
      if (MavlinkFtpTransferGuard.isActive) return;
      if (_isLoadingParameters) return;
      if (!_isMavlinkOrUnknownProtocol) return;
      // 慢速串口（第三方数传）：姿态上不去时**降档**，不是补发。
      // 旧逻辑走 _recoverRealtimeStreams → REQUEST_DATA_STREAM(ALL, 50)，
      // 等于"越卡越要"，链路一进入拥塞就再也出不来（现场 9~10s 延迟）。
      if (_isSlowSerialLink) {
        final hz = _currentAttitudeFrequencyHz();
        final target = _resolveStreamBudget().attitudeHz;
        if (hz >= target * 0.6) return;
        final canAutoTune = _userTelemetryStreamHz <= 0;
        final index = _slowSerialAttitudeSteps.indexOf(_slowSerialAttitudeHz);
        if (canAutoTune &&
            index >= 0 &&
            index < _slowSerialAttitudeSteps.length - 1) {
          _slowSerialAttitudeHz = _slowSerialAttitudeSteps[index + 1];
          debugPrint(
            '📉 [实时流自适应] 慢速串口 ATTITUDE ${hz.toStringAsFixed(1)}Hz '
            '低于目标 ${target.toStringAsFixed(0)}Hz 的 60%，'
            '降到 ${_slowSerialAttitudeHz.toStringAsFixed(0)}Hz 重发预算',
          );
        } else {
          debugPrint(
            '🔁 [实时流自适应] 慢速串口 ATTITUDE ${hz.toStringAsFixed(1)}Hz，'
            '已到最低档/用户指定，按现有预算重发',
          );
        }
        _applyStreamBudget(force: true);
        return;
      }
      // BLE 实测被飞控 stream_slowdown 统一压到 ~5Hz（模块 UART→BLE 桥吞吐
      // 只有 25 帧/s，飞控认为链路拥塞就整体降频）。原来按 20Hz 的 75%（15Hz）
      // 判定，等于每 8 秒都判定"丢流"并补发一次，反而把带宽搅得更紧。
      // 这里对 BLE 用绝对下限 3Hz（真掉到 3Hz 以下才补发），其它链路保持比例。
      final minHz = _usesConstrainedTelemetryStream
          ? (_isBleConnection
                ? 3.0
                : _effectiveConstrainedStreamHz * 0.75)
          : (_isMavlinkRemoteGuestLink
                ? _remoteAssistStreamHz * 0.75
                : (_isUserLimitedStreamRate
                      ? _userTelemetryStreamHz * 0.75
                      : 5.0));
      final hz = _currentAttitudeFrequencyHz();
      if (hz >= minHz) return;
      debugPrint(
        '⚠️ [实时流自适应] ATTITUDE ${hz.toStringAsFixed(2)}Hz < ${minHz.toStringAsFixed(1)}Hz，补发流恢复',
      );
      _recoverRealtimeStreams('adaptive_timer');
    });
  }

  void _stopAdaptiveRealtimeRecovery() {
    _adaptiveRealtimeRecoveryTimer?.cancel();
    _adaptiveRealtimeRecoveryTimer = null;
  }

  /// 用户在「遥测速率」设置里修改速率后调用：按新速率立即重新请求数据流，
  /// 并重新评估 SR 参数（避免之前被提到 50Hz）。
  void applyUserTelemetryStreamRate() {
    if (!_connectionService.isConnected) return;
    _lastRequestedStreamHzForLog = -1; // 强制下次刷新日志
    final hz = _resolveRequestStreamHz();
    debugPrint('⚙️ [遥测速率] 用户修改速率，立即按 ${hz}Hz 重新请求数据流');
    _recoverRealtimeStreams('user_rate_change');
    if (_hasReceivedHeartbeat && !_isLoadingParameters) {
      _checkAndSetStreamRateParametersForActivePort();
    }
  }

  /// Inspector / 分析工具：设置指定 MAVLink 消息发送频率（MAV_CMD_SET_MESSAGE_INTERVAL 511）
  /// BLE：用 `SET_MESSAGE_INTERVAL` 逐条控制消息频率。
  ///
  /// 为什么不靠 `SR1_` 参数：BLE 现在改成按需拉参，连接时参数表是空的，
  /// `_discoverSrPortIndices()` 找不到 SR1_xxx，整条 SR 分级就失效了，
  /// 飞控退回默认值 —— 实测 ATTITUDE 从 5.6Hz 掉到 1~3Hz，比之前更卡。
  /// `SET_MESSAGE_INTERVAL` 不依赖参数表，按消息逐条精确设，顺序可控。
  bool _streamBudgetApplied = false;

  /// SET_MESSAGE_INTERVAL 的 ACK 统计。
  ///
  /// COMMAND_ACK 只带 command + result，不带 message id，所以定位不到
  /// "哪一条被拒"。能回答的问题只有一个，但那是最重要的一个：
  /// **这个固件到底认不认 511**。全被拒就回退老的 REQUEST_DATA_STREAM。
  int _budgetAckOk = 0;
  int _budgetAckFail = 0;
  bool _budgetAckTimerRunning = false;
  bool _budgetFallbackTriggered = false;

  /// 飞控明确回过「No ap_message for mavlink id (X)」的 msgid。
  ///
  /// COMMAND_ACK 只带 command、不带 param1，没法知道是哪条被拒；
  /// 唯一的定位来源是固件那句 STATUSTEXT。收到就在本次连接内拉黑，
  /// 后续 force 重发不再带它 —— 否则每次重连都要再刷一条同样的提示。
  /// 换固件/换机型必须重新判定，所以断连时清空。
  final Set<int> _rejectedStreamMsgIds = <int>{};

  /// 预算表以外、正在持续推的报文。连上任何飞控都关掉，避免换机后把链路挤满。
  final Map<int, int> _unlistedStreamHits = {};
  DateTime? _unlistedStreamWindow;
  final Map<int, DateTime> _unlistedStreamSilencedAt = {};

  void _silenceUnlistedStream(int messageId) {
    if (!_usesConstrainedTelemetryStream) return;
    if (!_connectionService.isConnected || !_hasReceivedHeartbeat) return;
    if (_isLoadingParameters) return;
    if (MavlinkFtpTransferGuard.isActive || FlightLogTransferGuard.isActive) {
      return;
    }
    final plan = _resolveStreamBudget().effectivePlan;
    if (!LinkStreamBudget.shouldSilenceUnlisted(plan, messageId)) return;
    if (_rejectedStreamMsgIds.contains(messageId)) return;

    final now = DateTime.now();
    final silencedAt = _unlistedStreamSilencedAt[messageId];
    if (silencedAt != null &&
        now.difference(silencedAt) < const Duration(seconds: 12)) {
      return;
    }
    if (_unlistedStreamWindow == null ||
        now.difference(_unlistedStreamWindow!) > const Duration(seconds: 2)) {
      _unlistedStreamWindow = now;
      _unlistedStreamHits.clear();
    }
    final hits = (_unlistedStreamHits[messageId] ?? 0) + 1;
    _unlistedStreamHits[messageId] = hits;
    if (hits < 4) return;

    _unlistedStreamHits[messageId] = 0;
    _unlistedStreamSilencedAt[messageId] = now;
    debugPrint('⛔ [消息预算] 关掉多余报文 $messageId');
    unawaited(sendSetMessageInterval(messageId: messageId, rateHz: 0));
  }

  void _noteSetMessageIntervalAck(int result) {
    if (result == 0) {
      _budgetAckOk++;
    } else {
      _budgetAckFail++;
    }
  }

  /// 下发预算后 4 秒汇总一次回执。
  void _scheduleBudgetAckCheck() {
    if (_budgetAckTimerRunning) return;
    _budgetAckTimerRunning = true;
    Future.delayed(const Duration(seconds: 4), () {
      _budgetAckTimerRunning = false;
      final ok = _budgetAckOk;
      final fail = _budgetAckFail;
      _budgetAckOk = 0;
      _budgetAckFail = 0;
      if (!_connectionService.isConnected) return;

      if (ok == 0 && fail == 0) {
        debugPrint('⚠️ [消息预算] 未收到 511 回执，无法确认生效'
            '（单向链路或固件不回 ACK，按已生效处理）');
        return;
      }
      debugPrint('📊 [消息预算] 511 回执：接受 $ok 条，拒绝 $fail 条');
      if (ok == 0 && fail >= 3 && !_budgetFallbackTriggered) {
        _budgetFallbackTriggered = true;
        debugPrint('⛔ [消息预算] 固件疑似不支持 SET_MESSAGE_INTERVAL，'
            '回退 REQUEST_DATA_STREAM（精细分配失效，但至少有数据）');
        _fallbackToRequestDataStream();
      }
    });
  }

  /// 511 完全不可用时的兜底。只在"全被拒"时调用，所以不必担心
  /// 它会覆盖有效的 511 配置。
  void _fallbackToRequestDataStream() {
    if (!_connectionService.isConnected || !_shouldRequestMavlinkStreams) {
      return;
    }
    final fc = resolveMavlinkAutopilotCommandTarget();
    // 慢速串口绝不能回退到 50Hz —— 那正是把链路灌满、FTP 抢不到带宽的
    // 原因。回退只发生在固件不认 511 时，而 REQUEST_DATA_STREAM 是按
    // "分组"生效的：ALL=8 会让 RAW_SENS/POSITION 等十几条消息一起 8Hz，
    // 实际是 300+ 帧/s，照样超卖。这种兜底只能压低到 4Hz（约 170 帧/s），
    // 先保证链路能通，界面偏卡是可以接受的代价。
    final hz = _isSlowSerialLink ? 4 : _resolveRequestStreamHz();
    // 只开 ALL + EXTRA1：覆盖面够，又不会把每条分组流都拉一遍。
    for (final streamId in [0, 2]) {
      MavlinkCommandBuilder.requestDataStream(
        _connectionService,
        fc.$1,
        fc.$2,
        streamId,
        hz,
        1,
      );
    }
  }

  /// 把当前链路的消息预算下发到飞控（MAV_CMD_SET_MESSAGE_INTERVAL / 511）。
  ///
  /// 原实现只服务 BLE（`_applyBleMessageIntervals`），SPP / 4G 仍在用
  /// REQUEST_DATA_STREAM：既没法逐条关闭无关消息，又会被每 30 秒的
  /// 定时器整体冲掉。这里改成按链路预算统一下发，调用方不必再关心
  /// 自己是哪条链路 —— 分配规则集中在 [LinkStreamBudget]。
  void _applyStreamBudget({bool force = false, bool paramLoading = false}) {
    if (!_connectionService.isConnected) return;
    // USB 过去在这里被直接 return，理由是"USB CDC 直连走 SR 参数提频，
    // 不需要逐条 511"。现在 USB 不再发 REQUEST_DATA_STREAM(ALL) 了：
    // ArduPlane 会把它写进 EEPROM，覆盖用户手动设的 SR 参数并让重启也读回
    // 旧值（2026-12-04）。没有 ALL 之后，USB 的流控只能靠 511，所以这里
    // 必须放行，否则 USB 会退回飞控默认速率（22 类消息各 5~6Hz，姿态被挤到
    // 5Hz 左右），比原来更差。
    // 拉参期间只有"极简预算"本身能下发；普通预算的 force 重发必须让路，
    // 否则连接时序里 _requestDataStreamsImmediately() 会在拉参开始后
    // 把 1Hz 又改回 20Hz，MAVFTP 继续饿死。
    if (!paramLoading && _isLoadingParameters) return;
    if (_streamBudgetApplied && !force && !paramLoading) return;
    _streamBudgetApplied = true;
    _budgetAckOk = 0;
    _budgetAckFail = 0;
    if (force && !paramLoading) {
      _unlistedStreamSilencedAt.clear();
      _unlistedStreamHits.clear();
      _unlistedStreamWindow = null;
    }

    final budget = _resolveStreamBudget(paramLoading: paramLoading);
    // effectivePlan 对非 INAV 直接返回 plan 本体，这里必须复制再裁剪，
    // 否则会改坏 LinkStreamBudget 内部的表。
    final plan = Map<int, double>.from(budget.effectivePlan)
      ..removeWhere((id, _) => _rejectedStreamMsgIds.contains(id));
    if (plan.isEmpty) return;
    // 表里的先按下发。表外还在持续推的，由 _silenceUnlistedStream 关掉，
    // 换飞控也不用再改这张表。
    var delayMs = 0;
    for (final e in plan.entries) {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (!_connectionService.isConnected) return;
        // 拉参期间唯一该发 511 的就是"极简预算"本身，不能因为
        // _isLoadingParameters 为 true 就把自己跳过。
        if (!paramLoading && _isLoadingParameters) return;
        unawaited(
          sendSetMessageInterval(messageId: e.key, rateHz: e.value),
        );
      });
      delayMs += 80; // 串着发：一次 24 条会把自己挤爆，前面的会被丢掉
    }
    debugPrint('🎛️ [消息预算] ${budget.label} 下发 ${plan.length} 条'
        '（ATTITUDE ${budget.attitudeHz.toStringAsFixed(0)}Hz，'
        '飞控=${budget.autopilotFamily.name}）');
    _scheduleBudgetAckCheck();
  }

  Future<bool> sendSetMessageInterval({
    required int messageId,
    required double rateHz,
  }) async {
    if (!_connectionService.isConnected) return false;

    final fc = resolveMavlinkAutopilotCommandTarget();
    final intervalUs = rateHz > 0 ? (1000000 / rateHz).round() : -1;

    try {
      final command = MavlinkCommandBuilder.buildCommandLong(
        fc.$1,
        fc.$2,
        511,
        messageId.toDouble(),
        intervalUs.toDouble(),
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
      );
      return await _connectionService.sendData(command);
    } catch (e) {
      debugPrint('❌ [Inspector] SET_MESSAGE_INTERVAL 构建异常: $e');
      return false;
    }
  }

  /// 按指定频率请求 ATTITUDE 消息（4G 数传等限频链路）
  void _requestAttitudeMessageIntervalAtHz(double hz) {
    if (!_connectionService.isConnected) return;
    if (!_shouldRequestMavlinkStreams) return;

    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;

    const int attitudeMsgId = 30;
    final boundedHz = hz.clamp(1.0, 50.0);
    final intervalUs = (1000000 / boundedHz).round();

    try {
      final command = MavlinkCommandBuilder.buildCommandLong(
        targetSystem,
        targetComponent,
        511,
        attitudeMsgId.toDouble(),
        intervalUs.toDouble(),
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
      );

      _connectionService
          .sendData(command)
          .then((result) {
            if (result) {
              debugPrint(
                '✅ [数据流] 已发送SET_MESSAGE_INTERVAL命令（ATTITUDE, ${boundedHz.toStringAsFixed(1)}Hz, interval=${intervalUs}us）',
              );
            } else {
              debugPrint(
                '⚠️ [数据流] SET_MESSAGE_INTERVAL命令发送失败（ATTITUDE, ${boundedHz.toStringAsFixed(1)}Hz）',
              );
            }
          })
          .catchError((error) {
            debugPrint('❌ [数据流] SET_MESSAGE_INTERVAL命令发送异常: $error');
          });
    } catch (e) {
      debugPrint('❌ [数据流] SET_MESSAGE_INTERVAL命令构建异常: $e');
    }
  }

  /// 使用SET_MESSAGE_INTERVAL请求ATTITUDE消息频率（MAVLink 2.0推荐方式）
  void _requestAttitudeMessageInterval() {
    _requestAttitudeMessageIntervalAtHz(50.0);
  }

  /// 使用SET_MESSAGE_INTERVAL请求RC_CHANNELS消息频率（MAVLink 2.0推荐方式）
  /// 目的：提高不同飞控/链路下RC_CHANNELS可用性（部分飞控可能忽略REQUEST_DATA_STREAM）
  void _requestRcChannelsMessageInterval() {
    _requestRcChannelsMessageIntervalAtHz(10.0);
  }

  /// 遥控校准页：提高 RC_CHANNELS 回传频率，缩短虚拟摇杆→通道条显示延迟。
  void requestRcChannelsStreamForCalibration() {
    if (!_connectionService.isConnected || isMspProtocol) return;
    final fc = resolveMavlinkAutopilotCommandTarget();
    _requestRcChannelsMessageIntervalAtHz(10.0);
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      fc.$1,
      fc.$2,
      7,
      10,
      1,
    );
  }

  void _requestRcChannelsMessageIntervalAtHz(double hz) {
    if (!_connectionService.isConnected) {
      return;
    }
    if (!_shouldRequestMavlinkStreams) return;

    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;

    const int rcChannelsMsgId = 65;
    final boundedHz = hz.clamp(1.0, 50.0);
    final intervalUs = (1000000.0 / boundedHz).round();

    try {
      final command = MavlinkCommandBuilder.buildCommandLong(
        targetSystem,
        targetComponent,
        511, // MAV_CMD_SET_MESSAGE_INTERVAL
        rcChannelsMsgId.toDouble(),
        intervalUs.toDouble(),
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
      );

      _connectionService.sendData(command).catchError((_) => false);
    } catch (_) {}
  }

  /// 请求 SERVO_OUTPUT_RAW（ID=36）下发间隔，供「输出」页 PWM 与 RC 校准同步刷新。
  /// 部分固件/链路下仅 REQUEST_DATA_STREAM 时该消息频率极低或只收到一帧，界面会长期停在 TRIM（如 1500）。
  void _requestServoOutputRawMessageInterval() {
    _requestServoOutputRawMessageIntervalAtHz(10.0);
  }

  /// 输出设置页：确保 SERVO_OUTPUT_RAW 持续下发（含 BLE/4G 低频链路）。
  void requestServoOutputStreamForOutputPage() {
    if (!_connectionService.isConnected || isMspProtocol) return;
    if (!_shouldRequestMavlinkStreams) return;
    final hz = (_usesConstrainedTelemetryStream || _isUserLimitedStreamRate)
        ? _resolveRequestStreamHz().toDouble().clamp(2.0, 10.0).toDouble()
        : 10.0;
    _requestServoOutputRawMessageIntervalAtHz(hz);
    final fc = resolveMavlinkAutopilotCommandTarget();
    MavlinkCommandBuilder.requestDataStream(
      _connectionService,
      fc.$1,
      fc.$2,
      3, // MAV_DATA_STREAM_RAW_CONTROLLER → SERVO_OUTPUT_RAW
      hz.round(),
      1,
    );
  }

  void _requestServoOutputRawMessageIntervalAtHz(double hz) {
    if (!_connectionService.isConnected) {
      return;
    }
    if (!_shouldRequestMavlinkStreams) return;

    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;

    const int SERVO_OUTPUT_RAW_MSG_ID = 36;
    final boundedHz = hz.clamp(1.0, 50.0);
    final intervalUs = (1000000.0 / boundedHz).round();

    try {
      final command = MavlinkCommandBuilder.buildCommandLong(
        targetSystem,
        targetComponent,
        511, // MAV_CMD_SET_MESSAGE_INTERVAL
        SERVO_OUTPUT_RAW_MSG_ID.toDouble(),
        intervalUs.toDouble(),
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
      );

      _connectionService
          .sendData(command)
          .then((result) {
            if (result) {
              // debugPrint('✅ [数据流] SET_MESSAGE_INTERVAL（SERVO_OUTPUT_RAW, ${boundedHz}Hz, id=36）');
            }
          })
          .catchError((_) {});
    } catch (_) {}
  }

  /// 检查并设置数据流速率参数（如SR0_EXTRA1）
  /// 如果参数值小于目标值，则自动设置为目标值
  /// 用于确保ATTITUDE消息以50Hz发送
  void _checkAndSetStreamRateParameter(String paramName, double targetValue) {
    if (!_connectionService.isConnected) {
      debugPrint('⚠️ [数据流参数] 未连接，无法检查 $paramName');
      return;
    }

    // 等待参数加载完成（如果正在加载参数，等待加载完成）
    if (_isLoadingParameters) {
      debugPrint('⏳ [数据流参数] 参数加载中，等待加载完成后再检查 $paramName');
      // 延迟5秒后重试
      Future.delayed(const Duration(seconds: 5), () {
        if (_connectionService.isConnected && !_isLoadingParameters) {
          _checkAndSetStreamRateParameter(paramName, targetValue);
        }
      });
      return;
    }

    final fc = resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;

    debugPrint('🔍 [数据流参数] 开始检查 $paramName 参数（目标值: $targetValue）');
    debugPrint('📊 [数据流参数] 当前参数总数: ${_parameters.length}');

    // 检查参数是否存在
    final currentValue = _parameters[paramName];

    if (currentValue == null) {
      // 参数不存在，可能是参数还未加载完成，或者飞控不支持此参数
      debugPrint('⚠️ [数据流参数] 参数 $paramName 不存在');
      debugPrint(
        '📋 [数据流参数] 已加载的参数示例（前10个）: ${_parameters.keys.take(10).join(", ")}',
      );

      // 检查是否有类似的参数名（如SR1_EXTRA1, SR2_EXTRA1等）
      final similarParams = _parameters.keys
          .where((key) => key.contains('SR') && key.contains('EXTRA1'))
          .toList();
      if (similarParams.isNotEmpty) {
        debugPrint('💡 [数据流参数] 找到类似参数: ${similarParams.join(", ")}');
        debugPrint('💡 [数据流参数] 提示：BLE可能使用串口0，需要设置SR0_EXTRA1参数');
      }

      // 如果参数列表已加载完成，说明飞控不支持此参数，不再重试
      if (!_isLoadingParameters && _parameters.isNotEmpty) {
        debugPrint('ℹ️ [数据流参数] 参数列表已加载完成，飞控可能不支持 $paramName 参数');
        debugPrint('💡 [数据流参数] 建议：请手动在参数设置界面检查SR0_EXTRA1参数是否存在');
      } else {
        // 参数列表还在加载，延迟后重试
        debugPrint('⏳ [数据流参数] 参数列表可能未完全加载，2秒后重试...');
        Future.delayed(const Duration(seconds: 2), () {
          if (_connectionService.isConnected) {
            _checkAndSetStreamRateParameter(paramName, targetValue);
          }
        });
      }
      return;
    }

    debugPrint('📊 [数据流参数] 当前 $paramName = $currentValue（目标值: $targetValue）');

    // 检查当前值是否小于目标值
    if (currentValue < targetValue) {
      debugPrint(
        '🔧 [数据流参数] 检测到 $paramName = $currentValue，小于目标值 $targetValue，开始设置...',
      );
      debugPrint('💡 [数据流参数] 注意：某些飞控可能需要重启才能生效，设置后请观察ATTITUDE消息频率是否提升');

      // 设置参数
      const int paramType = 9; // MAV_PARAM_TYPE_REAL32
      MavlinkCommandBuilder.setParam(
            _connectionService,
            targetSystem,
            targetComponent,
            paramName,
            targetValue,
            paramType,
          )
          .then((success) {
            if (success) {
              // 更新本地参数缓存
              _parameters[paramName] = targetValue;
              _parameterTypes[paramName] = paramType;
              debugPrint(
                '✅ [数据流参数] $paramName 已设置为 $targetValue，这将提升ATTITUDE消息频率到50Hz',
              );
              debugPrint('💡 [数据流参数] 提示：如果ATTITUDE消息频率仍未提升，可能需要重启飞控才能生效');
              _alertService.addAlert(
                6,
                '${AppText.ui('已自动设置 ')}${paramName}${' = '}${targetValue}${AppText.ui(' 以提升数据流频率\n如果频率仍未提升，可能需要重启飞控')}',
                'SYSTEM',
              );

              // 延迟2秒后验证参数是否真的被设置（通过检查参数值）
              Future.delayed(const Duration(seconds: 2), () {
                final verifiedValue = _parameters[paramName];
                if (verifiedValue != null &&
                    (verifiedValue - targetValue).abs() < 0.1) {
                  debugPrint('✅ [数据流参数] 参数 $paramName 已确认设置为 $verifiedValue');
                } else {
                  debugPrint(
                    '⚠️ [数据流参数] 参数 $paramName 设置后验证失败，当前值: $verifiedValue，期望值: $targetValue',
                  );
                  debugPrint(
                    '💡 [数据流参数] 可能原因：1)飞控未响应参数设置 2)参数需要重启才能生效 3)参数被其他设置覆盖',
                  );
                }
              });
            } else {
              debugPrint('❌ [数据流参数] $paramName 设置失败（命令发送失败）');
              _alertService.addAlert(4, '${AppText.ui('设置 ')}${paramName}${AppText.ui(' 参数失败，请手动设置')}', 'SYSTEM');
            }
          })
          .catchError((error) {
            debugPrint('❌ [数据流参数] 设置 $paramName 异常: $error');
            _alertService.addAlert(4, '${AppText.ui('设置 ')}${paramName}${AppText.ui(' 参数异常: ')}${error}', 'SYSTEM');
          });
    } else {
      debugPrint(
        '✅ [数据流参数] $paramName = $currentValue，已满足要求（目标值: $targetValue）',
      );
      if (currentValue < targetValue * 0.8) {
        debugPrint(
          '💡 [数据流参数] 提示：虽然参数值已满足要求，但ATTITUDE消息频率可能仍较低，可能需要重启飞控才能完全生效',
        );
      }
    }
  }

  /// 扫描已加载参数中的 SRx 端口索引。
  Set<int> _discoverSrPortIndices() {
    final pattern = RegExp(r'^SR(\d+)_');
    final indices = <int>{};
    for (final key in _parameters.keys) {
      final match = pattern.firstMatch(key);
      if (match == null) continue;
      final idx = int.tryParse(match.group(1) ?? '');
      if (idx != null) indices.add(idx);
    }
    return indices;
  }

  /// 已被用户手动改过的 SR 参数名（大写），内存镜像。
  ///
  /// 首次访问时从 [StorageService] 读一次；参数页写入 SR* 时通过
  /// [noteSrUserOverride] 同步更新，避免每条 SR 参数都读一次磁盘。
  Set<String>? _srUserOverrides;

  Set<String> get _srUserOverrideSet =>
      _srUserOverrides ??= _storageService.loadSrUserOverrides();

  /// 登记"这个 SR 参数是用户手动定的"，自动流控以后不再改写它。
  void noteSrUserOverride(String paramName) {
    if (!StorageService.isSrRateParamName(paramName)) return;
    final upper = paramName.toUpperCase();
    _srUserOverrideSet.add(upper);
    debugPrint('📝 [SR 参数] 已登记用户手动设置：$upper（自动流控不再改写）');
  }

  /// 清除用户 SR 覆盖记录（用于「恢复自动」类操作）。
  Future<void> clearSrUserOverrides() async {
    _srUserOverrides = <String>{};
    await _storageService.setString(StorageService.srUserOverrideKey, '');
  }

  /// 将 SR 参数设为 [targetValue]（可升可降；不弹窗）。
  void _setStreamRateParameterExact(
    String paramName,
    double targetValue, {
    String logTag = '数据流参数',
  }) {
    if (!_connectionService.isConnected || _isLoadingParameters) return;

    // 用户手动改过的 SR 参数不再参与自动分级（2026-12-04）：
    // 否则每连一次就把人家的 10Hz 改回自动值，看起来像"设置不生效"。
    if (_srUserOverrideSet.contains(paramName.toUpperCase())) {
      debugPrint('🙅 [$logTag] $paramName 由用户手动设置过，跳过自动分级');
      return;
    }

    final currentValue = _parameters[paramName];
    if (currentValue == null) return;
    if ((currentValue - targetValue).abs() < 0.1) return;

    final fc = resolveMavlinkAutopilotCommandTarget();
    const int paramType = 9;
    debugPrint('🔧 [$logTag] $paramName: $currentValue → $targetValue Hz');
    MavlinkCommandBuilder.setParam(
          _connectionService,
          fc.$1,
          fc.$2,
          paramName,
          targetValue,
          paramType,
        )
        .then((success) {
          if (success) {
            // ★ 绝对不要把本地缓存直接改成目标值！
            //
            // setParam 返回 true 只代表「字节已写进链路」，飞控完全可能拒绝
            // （参数不存在 / 越界 / 只读 / BLE 上行丢包）。真值只能以飞控
            // 回传的 PARAM_VALUE 为准，由参数回传处理器更新 _parameters。
            //
            // 2026-11-30 排查 BLE 姿态卡顿时就栽在这里：参数页显示
            // SR0_EXTRA1=20、SR0_ADSB=0，看起来配置成功，实际飞控真值一直
            // 是默认（SR0_ 压根不是 BLE 的口），据此得出的结论全是错的。
            debugPrint('📤 [$logTag] $paramName → $targetValue 已发出，'
                '等待飞控 PARAM_VALUE 确认');
          } else {
            debugPrint('❌ [$logTag] $paramName → $targetValue 发送失败');
          }
        })
        .catchError((_) {});
  }

  /// USB 连接：提升各 SRx 关键流率（50/10 Hz）。
  ///
  /// 已被用户手动改过的参数一律跳过（见 `StorageService.srUserOverrideKey`）：
  /// 用户把 SR1_RAW_SENS 从 50 调成 10 是有意的，自动流程再把它顶回 50
  /// 会让人以为"设置没生效"（2026-12-04 现场）。
  void _checkAndSetStreamRateParametersForUsbHighRate() {
    final srIndices = _discoverSrPortIndices().toList()..sort();
    if (srIndices.isEmpty) {
      debugPrint('⚠️ [数据流参数] 未发现 SRx_EXTRA1，回退检查 SR0_EXTRA1');
      _checkAndSetStreamRateParameter('SR0_EXTRA1', 50.0);
      return;
    }

    debugPrint('🔍 [数据流参数] USB 链路，提升 SR 端口: ${srIndices.join(", ")}');

    const desiredRates = {
      'EXTRA1': 50.0,
      'RC_CHAN': 20.0,
      'POSITION': 10.0,
      'EXT_STAT': 10.0,
      'EXTRA2': 10.0,
    };

    final userOverrides = _srUserOverrideSet;
    var taskIndex = 0;
    for (final idx in srIndices) {
      for (final entry in desiredRates.entries) {
        final paramName = 'SR${idx}_${entry.key}';
        if (!_parameters.containsKey(paramName)) continue;
        if (userOverrides.contains(paramName.toUpperCase())) {
          debugPrint('🙅 [数据流参数] $paramName 由用户手动设置过，跳过自动提频');
          continue;
        }
        final delayMs = taskIndex * 140;
        taskIndex++;
        Future.delayed(Duration(milliseconds: delayMs), () {
          if (_connectionService.isConnected &&
              !_isLoadingParameters &&
              _isUsbLink) {
            _checkAndSetStreamRateParameter(paramName, entry.value);
          }
        });
      }
    }
  }

  /// 非 USB 连接：SR1+ 主界面 2Hz，次要 1Hz/0（跳过 SR0/USB）。
  void _applyTieredStreamRatesToNonUsbPorts() {
    final nonUsbIndices = _discoverSrPortIndices().where((i) => i > 0).toList()
      ..sort();
    if (nonUsbIndices.isEmpty) {
      // 参数表还没到时重试几次就够。旧实现没有次数上限：一旦参数表始终
      // 拿不到（例如全量拉参失败回退），这里会每 2 秒重试到天荒地老，
      // 既刷屏又白占链路。
      if (_srTierRetryCount >= 5) {
        debugPrint('⏹️ [SR分级] 多次未取到参数表，放弃 SR 分级（流率已由 '
            'SET_MESSAGE_INTERVAL 配置）');
        return;
      }
      _srTierRetryCount++;
      debugPrint('⏳ [SR分级] 未发现 SR1+ 参数，2秒后重试 '
          '($_srTierRetryCount/5)');
      Future.delayed(const Duration(seconds: 2), () {
        if (_connectionService.isConnected &&
            !_isLoadingParameters &&
            !_isUsbLink) {
          _applyTieredStreamRatesToNonUsbPorts();
        }
      });
      return;
    }
    _srTierRetryCount = 0;

    final link = _connectionService.currentType.name;
    final tieredRates = _isDtuCloudLink
        ? _dtuCloudSrTieredRates
        : (_usesConstrainedTelemetryStream
              ? _bleSrTieredRates
              : _nonUsbSrTieredRates);
    final tierLabel = _isDtuCloudLink
        ? '${AppText.ui('主界面 ')}${_dtuCloudStreamHz.toInt()}${'Hz'}'
        : (_usesConstrainedTelemetryStream
              ? '${AppText.ui('主界面 ')}${_effectiveConstrainedStreamHz.toInt()}${'Hz'}'
              : '${AppText.ui('主界面 ')}${_nonUsbMainUiStreamHz.toInt()}${AppText.ui('Hz，次要 1/0')}');
    debugPrint(
      '🔧 [SR分级] $link 链路：配置 SR${nonUsbIndices.join(", SR")}（$tierLabel，跳过 SR0）',
    );

    var taskIndex = 0;
    for (final idx in nonUsbIndices) {
      for (final entry in tieredRates.entries) {
        final paramName = 'SR${idx}_${entry.key}';
        if (!_parameters.containsKey(paramName)) continue;
        final delayMs = taskIndex * 140;
        taskIndex++;
        final target = entry.value;
        Future.delayed(Duration(milliseconds: delayMs), () {
          if (_connectionService.isConnected &&
              !_isLoadingParameters &&
              !_isUsbLink) {
            _setStreamRateParameterExact(paramName, target, logTag: AppText.ui('SR分级'));
          }
        });
      }
    }
  }

  /// 自动识别 SRx 并设置流率：USB 提升关键流；其余链路 SR1+ 分级 2/1/0。
  void _checkAndSetStreamRateParametersForActivePort() {
    if (!_connectionService.isConnected) return;
    if (_connectionService.currentType == ConnectionType.dtuLocator) return;

    final kind = _linkKind;

    // 受限链路（BLE / SPP / 4G）：流率完全由 511 预算决定，不碰 SR 参数。
    //
    // 这里曾有一版会写 SR0_*，理由是"USB 丝滑就是因为它写了 SR0_EXTRA1"。
    // 但真机读取证明 BLE 模块接在 SERIAL6，SR0 是 USB 口 —— 写的全是错的口；
    // 更麻烦的是 PARAM_SET 在 ArduPilot 上会持久化，一旦写成功，
    // 用户以后用 USB 连接时流率就被改坏（姿态只剩 20Hz）。
    if (kind == LinkKind.ble ||
        kind == LinkKind.spp ||
        kind == LinkKind.dtuCloud) {
      if (_isLoadingParameters) {
        Future.delayed(const Duration(seconds: 2), () {
          if (_connectionService.isConnected && !_isLoadingParameters) {
            _checkAndSetStreamRateParametersForActivePort();
          }
        });
        return;
      }
      // force：拉参期间下发的是极简预算，这里必须重发正式预算。
      _applyStreamBudget(force: true);
      return;
    }

    if (_isLoadingParameters) {
      Future.delayed(const Duration(seconds: 2), () {
        if (_connectionService.isConnected && !_isLoadingParameters) {
          _checkAndSetStreamRateParametersForActivePort();
        }
      });
      return;
    }

    if (_isUsbLink) {
      // 用户手动限速或受限链路时，不要把 SRx 提升到 50Hz（否则与低速链路冲突报错）。
      if (_isUserLimitedStreamRate || _usesConstrainedTelemetryStream) {
        debugPrint('🔧 [数据流参数] USB 链路用户限速/受限：跳过 SR 提频到 50Hz');
        return;
      }
      _checkAndSetStreamRateParametersForUsbHighRate();
      return;
    }

    _applyTieredStreamRatesToNonUsbPorts();
  }

  /// 获取报警服务
  AlertService get alertService => _alertService;

  /// 辅助函数：获取命令名称
  /// 参考：MAVLink官方命令定义 https://mavlink.io/zh/messages/common.html#MAV_CMD
  String _getCommandName(int command) {
    // 关键修复：验证command值是否在合理的MAVLink命令ID范围内
    // MAVLink标准命令ID范围：0-600
    // MAVLink扩展命令ID范围：2000-3000（如WINCH命令）
    // ArduPilot扩展命令ID范围：40000+（如42424=MAV_CMD_DO_START_MAG_CAL, 42425, 42426）
    // 排除明显无效的范围：600-2000之间的空白区域，以及3000-40000之间的空白区域
    if ((command > 600 && command < 2000) ||
        (command > 3000 && command < 40000)) {
      // debugPrint('⚠️ [命令名称] command值不在合理范围内($command)，可能是解析错误，返回错误提示');
      // debugPrint('🔍 [命令名称] 有效范围：0-600（标准命令）、2000-3000（扩展命令）或40000+（ArduPilot扩展命令）');
      return 'PARSE_ERROR($command)';
    }

    switch (command) {
      // 导航命令 (0-99)
      case 0:
        return 'MAV_CMD_RESERVED_0';
      case 1:
        return 'MAV_CMD_RESERVED_1';
      case 2:
        return 'MAV_CMD_RESERVED_2';
      case 3:
        return 'MAV_CMD_RESERVED_3';
      case 4:
        return 'MAV_CMD_RESERVED_4';
      case 5:
        return 'MAV_CMD_RESERVED_5';
      case 6:
        return 'MAV_CMD_RESERVED_6';
      case 7:
        return 'MAV_CMD_RESERVED_7';
      case 8:
        return 'MAV_CMD_RESERVED_8';
      case 9:
        return 'MAV_CMD_RESERVED_9';
      case 10:
        return 'MAV_CMD_RESERVED_10';
      case 11:
        return 'MAV_CMD_RESERVED_11';
      case 12:
        return 'MAV_CMD_RESERVED_12';
      case 13:
        return 'MAV_CMD_RESERVED_13';
      case 14:
        return 'MAV_CMD_RESERVED_14';
      case 15:
        return 'MAV_CMD_RESERVED_15';
      case 16:
        return 'MAV_CMD_NAV_WAYPOINT';
      case 17:
        return 'MAV_CMD_NAV_LOITER_UNLIM';
      case 18:
        return 'MAV_CMD_NAV_LOITER_TURNS';
      case 19:
        return 'MAV_CMD_NAV_LOITER_TIME';
      case 20:
        return 'MAV_CMD_NAV_RETURN_TO_LAUNCH';
      case 21:
        return 'MAV_CMD_NAV_LAND';
      case 22:
        return 'MAV_CMD_NAV_TAKEOFF';
      case 24:
        return 'MAV_CMD_NAV_TAKEOFF_LOCAL';
      case 25:
        return 'MAV_CMD_NAV_FOLLOW';
      case 120:
        return 'REQUEST_DATA_STREAM'; // 数据流请求命令
      case 176:
        return 'MAV_CMD_DO_SET_MODE';
      case 240:
        return 'MAV_CMD_PREFLIGHT_CALIBRATION';
      case 241:
        return 'MAV_CMD_PREFLIGHT_CALIBRATION';
      case 252:
        return 'MAV_CMD_COMPONENT_ARM_DISARM';
      case 400:
        return 'MAV_CMD_COMPONENT_ARM_DISARM';
      // ArduPilot罗盘校准命令（标准ID）
      case 424:
        return 'MAV_CMD_DO_START_MAG_CAL';
      case 425:
        return 'MAV_CMD_DO_CANCEL_MAG_CAL';
      // ArduPilot罗盘校准命令（扩展ID，Mission Planner使用）
      case 42424:
        return 'MAV_CMD_DO_START_MAG_CAL_EXTENDED';
      case 42425:
        return 'MAV_CMD_DO_ACCEPT_MAG_CAL_EXTENDED';
      case 42426:
        return 'MAV_CMD_DO_CANCEL_MAG_CAL_EXTENDED';
      default:
        return 'UNKNOWN($command)';
    }
  }

  /// 辅助函数：获取结果文本
  String _getResultText(int result) {
    switch (result) {
      case 0:
        return 'ACCEPTED';
      case 1:
        return 'TEMPORARILY_REJECTED';
      case 2:
        return 'DENIED';
      case 3:
        return 'UNSUPPORTED';
      case 4:
        return 'FAILED';
      case 5:
        return 'IN_PROGRESS';
      case 6:
        return 'CANCELLED';
      default:
        return 'UNKNOWN($result)';
    }
  }

  /// 对 baseMode 的解锁位（0x80）做防抖，避免高频链路下单包错误导致界面“已锁定/已解锁”来回跳
  void _applyBaseModeWithArmedDebounce(int parsedBaseMode) {
    const int armedBit = 0x80;
    final bool newArmed = (parsedBaseMode & armedBit) != 0;
    if (_suppressLockStateUpdate) {
      if (kDebugMode && newArmed) {
        debugPrint(
          '🔒 [锁定状态] 写参数期间忽略 HEARTBEAT 解锁位，不更新界面（raw=0x${parsedBaseMode.toRadixString(16)}）',
        );
      }
      // 强制清除 armed 位：onFlyModeData 先于本逻辑执行且不检查 suppress，可能已写入 0xd9 等错误值
      _telemetryData.baseMode = _telemetryData.baseMode & ~armedBit;
      return;
    }
    final bool currentArmed = (_telemetryData.baseMode & armedBit) != 0;

    if (newArmed == currentArmed) {
      // 与当前显示一致：直接采用，并清除防抖状态
      _telemetryData.baseMode = parsedBaseMode;
      _armedDebounceValue = null;
      _armedDebounceTime = null;
      return;
    }
    if (kDebugMode) {
      debugPrint(
        '🔒 [锁定状态] 界面将更新: ${currentArmed ? "已解锁" : "已锁定"} → ${newArmed ? "已解锁" : "已锁定"} (baseMode=0x${parsedBaseMode.toRadixString(16)})',
      );
    }

    final now = DateTime.now();
    if (_armedDebounceValue == null || _armedDebounceValue != newArmed) {
      // 新变化：开始/重置防抖
      _armedDebounceValue = newArmed;
      _armedDebounceTime = now;
      // 仅更新 baseMode 中非 ARMED 的位，保持界面显示不变
      _telemetryData.baseMode =
          (_telemetryData.baseMode & armedBit) | (parsedBaseMode & ~armedBit);
      return;
    }

    if (_armedDebounceTime != null &&
        now.difference(_armedDebounceTime!) >= _armedDebounceDuration) {
      // 同一新状态已持续超过防抖时间，采纳
      final bool previousArmed = (_telemetryData.baseMode & armedBit) != 0;
      _telemetryData.baseMode = parsedBaseMode;
      final bool adoptedArmed = (_telemetryData.baseMode & armedBit) != 0;
      if (previousArmed != adoptedArmed) {
        _flightLogService.handleDebouncedVehicleArmedChanged(
          wasArmed: previousArmed,
          nowArmed: adoptedArmed,
        );
      }
      _armedDebounceValue = null;
      _armedDebounceTime = null;
    } else {
      // 仍在防抖期内，仅更新非 ARMED 位
      _telemetryData.baseMode =
          (_telemetryData.baseMode & armedBit) | (parsedBaseMode & ~armedBit);
    }
  }

  /// 节流版本的 notifyListeners，避免过于频繁的UI更新
  /// 优化：关键数据使用微节流（60fps），非关键数据使用节流（10fps）
  void _throttledNotifyListeners({bool isCritical = false}) {
    // 性能监控：记录UI更新
    PerformanceMonitor().recordUiUpdate(isCritical: isCritical);

    // 关键数据：使用微节流（60fps，16ms间隔），平衡性能和流畅度
    if (isCritical) {
      final now = DateTime.now();
      // 修复：使用单独的关键数据时间戳，避免与非关键数据冲突
      if (_lastCriticalUpdateTime == null ||
          now.difference(_lastCriticalUpdateTime!) >= _criticalUpdateThrottle) {
        // 立即更新
        _lastCriticalUpdateTime = now;
        _lastUiUpdateTime = now; // 同时更新总时间戳
        _hasPendingUpdate = false;
        _pendingUiUpdateTimer?.cancel();
        _pendingUiUpdateTimer = null;
        _recordUiLatencySample();
        notifyListeners();
      } else {
        // 延迟更新（微节流）
        _hasPendingUpdate = true;
        if (_pendingUiUpdateTimer == null || !_pendingUiUpdateTimer!.isActive) {
          final delay =
              _criticalUpdateThrottle -
              now.difference(_lastCriticalUpdateTime!);
          // 确保延迟不为负
          final actualDelay = delay > Duration.zero ? delay : Duration.zero;
          _pendingUiUpdateTimer = Timer(actualDelay, () {
            if (_hasPendingUpdate) {
              _lastCriticalUpdateTime = DateTime.now();
              _lastUiUpdateTime = DateTime.now();
              _hasPendingUpdate = false;
              _pendingUiUpdateTimer = null;
              _recordUiLatencySample();
              notifyListeners();
            }
          });
        }
      }
      return;
    }

    // 非关键数据：使用节流机制（10fps，100ms间隔）
    final now = DateTime.now();
    if (_lastUiUpdateTime == null ||
        now.difference(_lastUiUpdateTime!) >= _uiUpdateThrottle) {
      // 立即更新
      _lastUiUpdateTime = now;
      _hasPendingUpdate = false;
      _pendingUiUpdateTimer?.cancel();
      _pendingUiUpdateTimer = null;
      _recordUiLatencySample();
      notifyListeners();
    } else {
      // 延迟更新
      _hasPendingUpdate = true;
      if (_pendingUiUpdateTimer == null || !_pendingUiUpdateTimer!.isActive) {
        final delay = _uiUpdateThrottle - now.difference(_lastUiUpdateTime!);
        // 确保延迟不为负
        final actualDelay = delay > Duration.zero ? delay : Duration.zero;
        _pendingUiUpdateTimer = Timer(actualDelay, () {
          if (_hasPendingUpdate) {
            _lastUiUpdateTime = DateTime.now();
            _hasPendingUpdate = false;
            _pendingUiUpdateTimer = null;
            _recordUiLatencySample();
            notifyListeners();
          }
        });
      }
    }
  }

  /// 清理积压的UI更新（用于界面切换时立即刷新，避免延迟）
  /// 调用此方法会立即执行所有待处理的更新，并重置节流定时器
  void flushPendingUiUpdates() {
    if (_hasPendingUpdate || _pendingUiUpdateTimer != null) {
      // 取消待处理的定时器
      _pendingUiUpdateTimer?.cancel();
      _pendingUiUpdateTimer = null;
      // 立即执行更新
      _lastUiUpdateTime = DateTime.now();
      _lastCriticalUpdateTime = DateTime.now();
      _hasPendingUpdate = false;
      notifyListeners();
      debugPrint('✅ [TelemetryProvider] 已清理积压的UI更新');
    }
  }

  @override
  void dispose() {
    _disposedForNotify = true;
    AppPerformanceHints.onVideoPlaybackActiveChanged = null;
    if (_upgradeModeListenerRegistered) {
      _connectionService.isAm32ExclusiveModeNotifier.removeListener(
        _onUpgradeModeChanged,
      );
      _upgradeModeListenerRegistered = false;
    }
    _connectionService.secondaryVehiclesNotifier.removeListener(
      _refreshSecondarySubscriptions,
    );
    for (final sub in _secondarySubscriptions.values) {
      sub.cancel();
    }
    _secondarySubscriptions.clear();
    for (final parser in _secondaryParsers.values) {
      parser.dispose();
    }
    _secondaryParsers.clear();
    _mavlinkParser.dispose();
    _dataSubscription?.cancel();
    _protocolDetectedSub?.cancel();
    _protocolDetectedSub = null;
    _connectionCheckTimer?.cancel();
    _deferredConnectionStatusTimer?.cancel();
    _systemAlertCheckTimer?.cancel();
    _telemetryBroadcastTimer?.cancel();
    _paramLoadTimeoutTimer?.cancel();
    _commandTimeoutTimer?.cancel();
    _pendingUiUpdateTimer?.cancel();
    _performanceReportTimer?.cancel();
    _dataStreamRefreshTimer?.cancel();
    _messageFrequencyReportTimer?.cancel(); // 停止消息频率报告
    // 以下 8 个定时器此前只在「断开/换阶段」时取消，provider 被 dispose 时若
    // 还在跑，回调里会碰已释放的对象（notifyListeners 会直接抛断言）。
    _paramLoadUpdateTimer?.cancel();
    _paramLoadUpdateTimer = null;
    _fcScreenParamLoadTimeoutTimer?.cancel();
    _heartbeatWaitTimer?.cancel();
    _heartbeatWindowTimer?.cancel();
    _bleGapFillTimer?.cancel();
    _backgroundParamGapFillTimer?.cancel();
    _hlOnlyDetectionTimer?.cancel();
    _mainUiStatsReportTimer?.cancel();
    _postParamRealtimeWatchdogTimer?.cancel();
    _adaptiveRealtimeRecoveryTimer?.cancel();
    _lowLatencyParsePumpRunning = false;
    _lowLatencyPacketQueue.clear();
    _frameDropLevel = 0;
    if (_mpStyleShadow != null) {
      final s = _mpStyleShadow!.stats;
      debugPrint(
        '📊 [G3-3 影子评估] mp_style: valid=${s.validFrames} invalid=${s.invalidFrames} '
        'crcFail=${s.crcFailures} resync=${s.resyncCount} dropped=${s.bytesDropped}',
      );
    }
    RemoteIdOutboundService.instance.dispose();
    // 关闭罗盘校准进度StreamController
    _compassCalProgressController.close();
    _accelCalVehiclePosController.close();
    super.dispose();
  }

  /// 过滤 STATUSTEXT 中不可显示字符，避免二进制/误解码内容在报警中显示为乱码（如菱形问号）
  static String _sanitizeStatustextForDisplay(String text) {
    if (text.isEmpty) return text;
    const int replacementChar = 0xFFFD;
    final buffer = StringBuffer();
    for (final codeUnit in text.codeUnits) {
      if (codeUnit == 0x09 || codeUnit == 0x0A || codeUnit == 0x0D) {
        buffer.writeCharCode(codeUnit);
      } else if (codeUnit >= 0x20 && codeUnit != replacementChar) {
        buffer.writeCharCode(codeUnit);
      }
      // 丢弃控制字符及 U+FFFD，避免二进制当文本显示
    }
    return buffer.toString();
  }

  /// 处理单条STATUSTEXT消息（非多部分）
  void _processStatusTextMessage(int severity, String text) {
    final textLower = text.toLowerCase();

    // 固件否认某个 msgid 时，本次连接内不再对它下发 511。
    // 触发条件是 ArduPilot 的「No ap_message for mavlink id (105)」。
    if (textLower.contains('ap_message')) {
      final rejected = RegExp(
        r'No\s+ap_message\s+for\s+mavlink\s+(?:message|msg)?\s*(?:id)?\s*[:(=]?\s*(\d+)\)?',
        caseSensitive: false,
      ).firstMatch(text);
      final id = rejected == null ? null : int.tryParse(rejected.group(1)!);
      if (id != null && _rejectedStreamMsgIds.add(id)) {
        debugPrint('🚫 [消息预算] 固件否认 msgId=$id，本次连接不再下发');
      }
    }

    // 兜底：识别遥控/链路失控提示（参考 Mission Planner 常见提示：Radio failsafe / RC failsafe / No RC Receiver）
    // 注意：不同固件可能会发送不同文本，这里做“宽松匹配”，用来避免RSSI长期卡在最后一次值（如100%）
    final isRcFailsafeText =
        textLower.contains('radio failsafe') ||
        textLower.contains('rc failsafe') ||
        textLower.contains('no rc receiver') ||
        // 中文提示（常见）
        (textLower.contains('遥控') &&
            (textLower.contains('失控') || textLower.contains('丢失'))) ||
        // 其他英文变体
        (textLower.contains('rc') &&
            (textLower.contains('lost') || textLower.contains('loss')));
    if (isRcFailsafeText) {
      _markRcFailsafeIndicatedNow();
      if (_telemetryData.rssi > 0 || _telemetryData.lq > 0) {
        _telemetryData.rssi = 0;
        _telemetryData.lq = 0;
        notifyListeners();
      }
    }

    final isCalibrationRelated =
        textLower.contains('校准') ||
        textLower.contains('calibration') ||
        textLower.contains('cal') ||
        textLower.contains('accel') ||
        textLower.contains('compass') ||
        textLower.contains('mag');
    // final isCompassCalibration = textLower.contains('compass') || textLower.contains('mag') ||
    //                              (textLower.contains('calibration') && !textLower.contains('accel'));

    if (isCalibrationRelated) {
      // 已关闭STATUSTEXT日志输出
      // debugPrint('📢 [STATUSTEXT] severity=$severity (${getSeverityText(severity)})');
      // debugPrint('📢 [STATUSTEXT] systemId=$systemId, componentId=$componentId');
      // debugPrint('📢 [STATUSTEXT] text: "$text"');
      // debugPrint('📢 [STATUSTEXT] 是否为罗盘校准: $isCompassCalibration');
      // debugPrint('📢 [STATUSTEXT] 时间戳: ${DateTime.now()}');
    }

    // 提取飞控型号信息（通常在 INFO/NOTICE 级别的 STATUSTEXT 中）
    // 格式：如 "AET-H743-Basic C030002D 3433510F 32363337"、"Pixhawk 4 0030002D ..."
    // 放宽 severity：5=NOTICE, 6=INFO, 7=NOTICE, 8=DEBUG（与 MP 对齐，部分飞控用不同级别发送）
    if (severity >= 5 && severity <= 8) {
      _extractFlightControllerInfo(text);
      _extractFirmwareInfo(text);
    }

    if (text.startsWith('[cal]')) {
      onEscCalibrationStatustext?.call(text);
    }

    if (text.startsWith('RCOut:')) {
      final parsed = RcOutBannerParser.parse(text);
      if (parsed.raw != _rcOutBanner.raw ||
          parsed.initializing != _rcOutBanner.initializing ||
          parsed.segments.length != _rcOutBanner.segments.length) {
        _rcOutBanner = parsed;
        notifyListeners();
      }
    }

    // 显示所有STATUSTEXT（与 Mission Planner 一致：直接展示飞控英文短句，仅做不可见字符过滤）
    if (text.trim().isNotEmpty) {
      if (isCalibrationRelated) {
        // debugPrint('📢 [STATUSTEXT] 准备添加到AlertService...');
      }
      final displayText = _sanitizeStatustextForDisplay(text);
      if (displayText.trim().isNotEmpty) {
        _alertService.addAlert(severity, displayText, 'STATUSTEXT');
        StatustextDialogHelper.showStatustextDialog(severity, displayText);
      }
      if (isCalibrationRelated) {
        // debugPrint('✅ [STATUSTEXT] 已添加到AlertService，当前报警数量=${_alertService.alertHistory.length}');
        // debugPrint('📢 [STATUSTEXT] ========== STATUSTEXT处理完成 ==========');
      }

      // 特别关注模式切换相关的消息
      if (textLower.contains('mode') ||
          textLower.contains('模式') ||
          textLower.contains('set') ||
          textLower.contains('设置') ||
          textLower.contains('reject') ||
          textLower.contains('拒绝') ||
          textLower.contains('denied') ||
          textLower.contains('deny') ||
          textLower.contains('command') ||
          textLower.contains('命令') ||
          textLower.contains('ack') ||
          textLower.contains('确认')) {
        // debugPrint('⚠️ [STATUSTEXT] ⚠️ 可能包含模式切换相关消息: "$text"');
      }
    }
  }

  /// 处理多部分STATUSTEXT消息片段
  void _processStatusTextChunk(
    int id,
    int chunkSeq,
    int severity,
    String text,
  ) {
    final now = DateTime.now();

    // 初始化消息缓存（如果不存在）
    if (!_statusTextChunks.containsKey(id)) {
      _statusTextChunks[id] = {};
      _statusTextSeverity[id] = severity;
      _statusTextTimestamps[id] = now;
    }

    // 更新时间戳
    _statusTextTimestamps[id] = now;

    // 保存severity（使用第一个片段的severity）
    if (!_statusTextSeverity.containsKey(id)) {
      _statusTextSeverity[id] = severity;
    }

    // 移除null字符（如果存在）
    final cleanText = text.replaceAll('\x00', '').trim();

    // 如果文本为空，跳过
    if (cleanText.isEmpty) {
      return;
    }

    // 保存片段
    _statusTextChunks[id]![chunkSeq] = cleanText;

    // 检查是否收到所有片段
    // 方法1：如果文本中包含null字符（在trim之前），说明这是最后一个片段
    // 方法2：如果文本长度小于50（STATUSTEXT最大长度是50），可能是最后一个片段
    // 方法3：延迟检查 - 如果0.5秒内没有收到新片段，认为消息完整
    final hasNullChar = text.contains('\x00');
    final isShortText = cleanText.length < 50;

    if (hasNullChar || isShortText) {
      // 可能是最后一个片段，延迟一点再检查（给其他片段一点时间到达）
      Future.delayed(const Duration(milliseconds: 200), () {
        // 再次检查时间戳，如果200ms内没有新片段，认为消息完整
        if (_statusTextTimestamps.containsKey(id)) {
          final timeSinceLastChunk = DateTime.now().difference(
            _statusTextTimestamps[id]!,
          );
          if (timeSinceLastChunk.inMilliseconds >= 150) {
            // 拼接所有片段
            final chunks = _statusTextChunks[id]!;
            final sortedChunks = chunks.keys.toList()..sort();
            final fullText = sortedChunks
                .map((seq) => chunks[seq] ?? '')
                .join('');

            // 处理完整的消息
            _processStatusTextMessage(
              _statusTextSeverity[id] ?? severity,
              fullText,
            );

            // 清除缓存
            _statusTextChunks.remove(id);
            _statusTextSeverity.remove(id);
            _statusTextTimestamps.remove(id);
          }
        }
      });
    }

    // 清理超时的缓存（防止内存泄漏）
    _cleanupExpiredStatusTextChunks();
  }

  /// 清理超时的STATUSTEXT消息缓存
  void _cleanupExpiredStatusTextChunks() {
    final now = DateTime.now();
    final expiredIds = <int>[];

    for (var entry in _statusTextTimestamps.entries) {
      if (now.difference(entry.value) > _statusTextTimeout) {
        expiredIds.add(entry.key);
      }
    }

    for (var id in expiredIds) {
      debugPrint('⚠️ [STATUSTEXT] 消息片段超时，清除缓存: id=$id');
      _statusTextChunks.remove(id);
      _statusTextSeverity.remove(id);
      _statusTextTimestamps.remove(id);
    }
  }

  /// 从STATUSTEXT消息中提取飞控型号信息（对齐 MP：按内容分流，兼容非 AET）
  /// 固件行（含 copter/rover/plane）仅由 _extractFirmwareInfo 处理，不作为板名行。
  /// 板名+UID 行格式：板名（可含空格如 "Pixhawk 4"）+ 空格 + 三组 8 位十六进制
  void _extractFlightControllerInfo(String text) {
    final textLower = text.toLowerCase();
    // 固件行：含 copter/rover/plane 仅作固件，不当作板名行（避免 "ArduPlane V4.6.3" 被误当板名）
    if (textLower.contains('copter') ||
        textLower.contains('rover') ||
        textLower.contains('plane')) {
      return;
    }
    // 板名+UID 行：板名（支持 "Pixhawk 4" 等带空格） + 三组 8 位十六进制（与 MP 逻辑对齐）
    // 不强制 $ 结尾，兼容 STATUSTEXT 可能带尾部填充或额外字符
    final boardLinePattern = RegExp(
      r'^(.+?)\s+([0-9A-Fa-f]{8}\s+[0-9A-Fa-f]{8}\s+[0-9A-Fa-f]{8})',
    );
    final boardMatch = boardLinePattern.firstMatch(text.trim());
    if (boardMatch == null) return;

    final idStr = boardMatch.group(2)?.trim();
    var fcName = boardMatch.group(1)?.trim();
    if (fcName == null || fcName.isEmpty) return;
    // 优先 AET-* 型号（精确匹配）；否则用整段板名（兼容 Pixhawk 4、Cube 等带空格板名）
    final aetPattern = RegExp(r'\b(AET-[A-Za-z0-9][\w-]*)\b');
    final aetMatch = aetPattern.firstMatch(text);
    if (aetMatch != null) fcName = aetMatch.group(1)?.trim() ?? fcName;

    if (_telemetryData.flightControllerName != fcName ||
        _telemetryData.flightControllerId != idStr) {
      _telemetryData.flightControllerName = fcName;
      _telemetryData.flightControllerId = idStr;
      _storageService.setString('detected_flight_controller_name', fcName);
      if (idStr != null && idStr.isNotEmpty) {
        _storageService.setString('detected_flight_controller_id', idStr);
      }
      debugPrint('✅ [飞控型号检测] 从STATUSTEXT消息中检测到飞控型号: $fcName');
      if (idStr != null && idStr.isNotEmpty) {
        debugPrint('✅ [飞控型号检测] 飞控ID: $idStr');
      }
      notifyListeners();
    }
  }

  /// 已补过固件信息的连接世代，避免协议反复改判时重复问飞控。
  int? _mspFirmwareInfoEpoch;

  /// MSP 链路没有 STATUSTEXT，固件名/版本只能靠 MSP_FC_VARIANT / MSP_FC_VERSION 补。
  ///
  /// 设备详情页底部那行「飞控 / 固件版本」原本只吃 MAVLink 的 STATUSTEXT，
  /// INAV / Betaflight 走 MSP 时永远是 `--`，用户会以为链路没识别成功。
  /// 每次都只在「识别到 MSP」后补一次，失败就保持 `--`（老固件可能不回这两条）。
  Future<void> _refreshMspFirmwareInfoForUi() async {
    final cs = _connectionService;
    if (!cs.isConnected || cs.detectedProtocol != ProtocolType.msp) return;
    final epoch = cs.connectionUiEpoch.value;
    if (_mspFirmwareInfoEpoch == epoch) return;

    final client = cs.sharedMspClient;
    try {
      client.start();
      final variantResp = await client.request(
        code: 2, // MSP_FC_VARIANT
        timeout: const Duration(milliseconds: 900),
        retries: 1,
        allowWhenNonMspProtocol: true,
      );
      final variant = ascii
          .decode(variantResp.payload.take(4).toList(), allowInvalid: true)
          .trim()
          .toUpperCase();

      final versionResp = await client.request(
        code: 3, // MSP_FC_VERSION
        timeout: const Duration(milliseconds: 900),
        retries: 1,
        allowWhenNonMspProtocol: true,
      );
      final payload = versionResp.payload;
      if (payload.length < 3) return;
      if (!cs.isConnected || cs.detectedProtocol != ProtocolType.msp) return;

      final name = variant == 'BTFL' ? 'Betaflight' : 'INAV';
      final version = '${payload[0]}.${payload[1]}.${payload[2]}';
      _mspFirmwareInfoEpoch = epoch;
      var changed = false;
      if (_telemetryData.firmwareName != name) {
        _telemetryData.firmwareName = name;
        changed = true;
      }
      if (_telemetryData.firmwareVersion != version) {
        _telemetryData.firmwareVersion = version;
        changed = true;
      }
      if (changed) {
        debugPrint('✅ [固件信息检测] MSP 链路读到 $name $version');
        notifyListeners();
      }
    } catch (_) {
      // 老固件不回 FC_VARIANT / FC_VERSION：保持 `--` 即可，不打扰用户。
    }
  }

  /// 从STATUSTEXT消息中提取固件信息
  /// 典型格式：
  /// - "ArduPlane V4.6.3 (57d82d0e)"
  /// - "ArduCopter V4.5.4"
  void _extractFirmwareInfo(String text) {
    final px4Pattern = RegExp(
      r'\bPX4\s+v?(\d+(?:\.\d+){1,3}(?:[-+][0-9A-Za-z\.\-+]+)?)\b(?:\s*\(([^)]+)\))?',
      caseSensitive: false,
    );
    final px4Match = px4Pattern.firstMatch(text);
    if (px4Match != null) {
      final fwVerRaw = px4Match.group(1)?.trim();
      final fwBuild = px4Match.group(2)?.trim();
      if (fwVerRaw != null && fwVerRaw.isNotEmpty) {
        final fwVersion = fwVerRaw.startsWith('V') ? fwVerRaw : 'V$fwVerRaw';
        var changed = false;
        if (_telemetryData.firmwareName != 'PX4') {
          _telemetryData.firmwareName = 'PX4';
          changed = true;
        }
        if (_telemetryData.firmwareVersion != fwVersion) {
          _telemetryData.firmwareVersion = fwVersion;
          changed = true;
        }
        final normalizedBuild = (fwBuild != null && fwBuild.isNotEmpty)
            ? fwBuild
            : null;
        if (_telemetryData.firmwareBuild != normalizedBuild) {
          _telemetryData.firmwareBuild = normalizedBuild;
          changed = true;
        }
        if (changed) {
          debugPrint(
            '✅ [固件信息检测] 从STATUSTEXT检测到PX4: ${_telemetryData.firmwareDisplay ?? "PX4 $fwVersion"}',
          );
          notifyListeners();
        }
      }
      return;
    }

    // 支持 INAV 固件版本（STATUSTEXT / 启动横幅）
    final inavPattern = RegExp(
      r'\bINAV\s+v?(\d+(?:\.\d+){1,3}(?:[-+][0-9A-Za-z\.\-+]+)?)\b',
      caseSensitive: false,
    );
    final inavMatch = inavPattern.firstMatch(text);
    if (inavMatch != null) {
      final fwVerRaw = inavMatch.group(1)?.trim();
      if (fwVerRaw != null && fwVerRaw.isNotEmpty) {
        final fwVersion = fwVerRaw.startsWith('V') ? fwVerRaw : 'V$fwVerRaw';
        var changed = false;
        if (_telemetryData.firmwareName != 'INAV') {
          _telemetryData.firmwareName = 'INAV';
          changed = true;
        }
        if (_telemetryData.firmwareVersion != fwVersion) {
          _telemetryData.firmwareVersion = fwVersion;
          changed = true;
        }
        if (changed) {
          debugPrint(
            '✅ [固件信息检测] 从STATUSTEXT检测到INAV: ${_telemetryData.firmwareDisplay ?? "INAV $fwVersion"}',
          );
          notifyListeners();
        }
      }
      return;
    }

    // 支持常见 ArduPilot 固件名称
    final firmwarePattern = RegExp(
      r'\b(Ardu(?:Copter|Plane|Rover|Sub|Blimp|Heli|Tracker))\s+V(\d+(?:\.\d+){1,3}(?:[-+][0-9A-Za-z\.\-+]+)?)\b(?:\s*\(([^)]+)\))?',
    );
    final match = firmwarePattern.firstMatch(text);
    if (match == null) return;

    final fwName = match.group(1)?.trim();
    final fwVerRaw = match.group(2)?.trim();
    final fwBuild = match.group(3)?.trim();
    if (fwName == null ||
        fwName.isEmpty ||
        fwVerRaw == null ||
        fwVerRaw.isEmpty)
      return;

    final fwVersion = 'V$fwVerRaw';

    var changed = false;
    if (_telemetryData.firmwareName != fwName) {
      _telemetryData.firmwareName = fwName;
      changed = true;
    }
    if (_telemetryData.firmwareVersion != fwVersion) {
      _telemetryData.firmwareVersion = fwVersion;
      changed = true;
    }

    // build/hash 允许为空；空时清空旧值，避免显示过期hash
    final normalizedBuild = (fwBuild != null && fwBuild.isNotEmpty)
        ? fwBuild
        : null;
    if (_telemetryData.firmwareBuild != normalizedBuild) {
      _telemetryData.firmwareBuild = normalizedBuild;
      changed = true;
    }

    if (changed) {
      debugPrint(
        '✅ [固件信息检测] 从STATUSTEXT检测到固件: ${_telemetryData.firmwareDisplay ?? "$fwName $fwVersion"}',
      );
      notifyListeners();
    }
  }

  /// 更新ATTITUDE消息接收统计（用于诊断刷新频率问题）
  void _updateAttitudeMessageStatistics() {
    final now = DateTime.now();

    // 初始化统计
    if (_attitudeMessageStartTime == null) {
      _attitudeMessageStartTime = now;
      _attitudeMessageCount = 0;
      if (_enableAttitudeFrequencyReport) {
        _startMessageFrequencyReport();
      }
    }

    _attitudeMessageCount++;

    // 计算频率（每秒更新一次）
    if (_attitudeMessageStartTime != null) {
      final elapsed = now.difference(_attitudeMessageStartTime!);
      if (elapsed.inSeconds > 0) {
        _attitudeMessageFrequency = _attitudeMessageCount / elapsed.inSeconds;
      }
    }
  }

  /// 启动消息频率报告定时器（每5秒报告一次）
  void _startMessageFrequencyReport() {
    _messageFrequencyReportTimer?.cancel();
    _messageFrequencyReportTimer = Timer.periodic(const Duration(seconds: 5), (
      timer,
    ) {
      if (_connectionService.isConnected) {
        if (_attitudeMessageStartTime != null && _attitudeMessageCount > 0) {
          final elapsed = DateTime.now().difference(_attitudeMessageStartTime!);
          final currentFreq = elapsed.inSeconds > 0
              ? _attitudeMessageCount / elapsed.inSeconds
              : 0.0;

          // 链路接收频率（仅 BLE 有原生统计；其他链路通过后续统计兜底）
          final linkFreq = _connectionService.bleReceiveFrequency;

          debugPrint(
            '📊 [ATTITUDE消息频率] 接收频率: ${currentFreq.toStringAsFixed(2)}Hz, '
            '总接收次数: $_attitudeMessageCount, '
            '运行时间: ${elapsed.inSeconds}秒',
          );

          // 同时显示链路数据接收频率（如果可用）
          if (linkFreq > 0) {
            debugPrint('   链路数据接收频率: ${linkFreq.toStringAsFixed(2)}Hz (对比参考)');
            final ratio = currentFreq > 0 ? (linkFreq / currentFreq) : 0.0;
            if (ratio > 5.0) {
              debugPrint('   ⚠️ 链路接收频率远高于ATTITUDE消息频率，可能是消息解析或飞控发送频率问题');
            } else if (ratio < 2.0 && linkFreq < 10.0) {
              debugPrint('   ⚠️ 链路接收频率也较低，可能是链路参数或设备限制问题');
            }
          }

          // 根据频率范围提供不同的诊断信息
          if (currentFreq < 2.0) {
            debugPrint(
              '⚠️ [ATTITUDE消息警告] 接收频率过低 (${currentFreq.toStringAsFixed(2)}Hz)，可能影响地平仪刷新！',
            );
            // 触发频率过低告警
            _checkFrequencyAlert(currentFreq);
          } else if (currentFreq < 10.0) {
            final expectedHz = _usesConstrainedTelemetryStream
                ? _effectiveConstrainedStreamHz
                : (_isSlowSerialLink
                      ? _resolveStreamBudget().attitudeHz
                      : 50.0);
            if (_usesConstrainedTelemetryStream &&
                currentFreq >= _effectiveConstrainedStreamHz * 0.5) {
              final link = _isDtuCloudLink ? '4G数传' : 'BLE';
              debugPrint(
                'ℹ️ [ATTITUDE消息] $link姿态频率 ${currentFreq.toStringAsFixed(2)}Hz（目标 ${expectedHz.toStringAsFixed(0)}Hz）',
              );
            } else {
              debugPrint(
                '⚠️ [ATTITUDE消息警告] 接收频率偏低 (${currentFreq.toStringAsFixed(2)}Hz)，期望${expectedHz.toStringAsFixed(0)}Hz',
              );
              debugPrint('   可能原因: 1)飞控未响应数据流请求 2)链路带宽/参数竞争 3)飞控流控配置限制');
            }
          } else if (currentFreq < 30.0 && !_usesConstrainedTelemetryStream) {
            debugPrint(
              'ℹ️ [ATTITUDE消息] 接收频率中等 (${currentFreq.toStringAsFixed(2)}Hz)，期望50Hz',
            );
          }
        }
      } else {
        timer.cancel();
      }
    });
  }

  /// 停止消息频率报告并重置统计
  void _stopMessageFrequencyReport() {
    _messageFrequencyReportTimer?.cancel();
    _messageFrequencyReportTimer = null;
    _postParamRealtimeWatchdogTimer?.cancel();
    _postParamRealtimeWatchdogTimer = null;
    _adaptiveRealtimeRecoveryTimer?.cancel();
    _adaptiveRealtimeRecoveryTimer = null;
    _attitudeMessageCount = 0;
    _attitudeMessageStartTime = null;
    _attitudeMessageFrequency = 0.0;
    // 断连后重置，下次连接重新下发 BLE 消息间隔
    _streamBudgetApplied = false;
    // 慢速串口的自动降档只对本次连接有效：换一条线（或换飞控）后
    // 必须从 20Hz 重新试起，否则会把上一台设备的结论带到新链路上。
    _slowSerialAttitudeHz = _slowSerialAttitudeSteps.first;
    // 换飞控/换固件后支持集可能完全不同，黑名单不能跨连接复用
    _rejectedStreamMsgIds.clear();
    _unlistedStreamHits.clear();
    _unlistedStreamWindow = null;
    _unlistedStreamSilencedAt.clear();
  }

  /// 检查频率过低告警
  void _checkFrequencyAlert(double frequency) {
    // 拉参期间把遥测主动压到 1Hz 是设计行为（让带宽给 MAVFTP），
    // 不是链路故障 —— 这里弹红条只会让用户以为数传坏了。
    if (_isLoadingParameters) return;
    // 如果频率低于1.5Hz，添加告警
    if (frequency < 1.5) {
      final alertService = AlertService();
      // 避免重复告警（每30秒最多一次）
      final now = DateTime.now();
      if (_lastFrequencyAlertTime == null ||
          now.difference(_lastFrequencyAlertTime!) >=
              const Duration(seconds: 30)) {
        _lastFrequencyAlertTime = now;
        alertService.addAlert(
          3, // ERROR级别
          '${AppText.ui('链路数据接收频率过低 (')}${frequency.toStringAsFixed(1)}${AppText.ui('Hz)，可能影响界面刷新')}',
          'LINK_FREQUENCY',
        );
      }
    }
  }

  /// 获取当前ATTITUDE消息接收频率（用于外部查询）
  double get attitudeMessageFrequency => _attitudeMessageFrequency;

  /// 更新主界面刷新统计
  void _updateMainUiRefreshStatistics(bool isCritical) {
    final now = DateTime.now();

    // 初始化统计（仅在连接状态下）
    if (_mainUiStatsStartTime == null && _connectionService.isConnected) {
      _mainUiStatsStartTime = now;
      _mainUiUpdateCount = 0;
      _mainUiCriticalUpdateCount = 0;
      if (_enableMainUiStatsReport) {
        _startMainUiStatsReport();
      }
    }

    // 只有在统计已启动时才计数
    if (_mainUiStatsStartTime != null) {
      _mainUiUpdateCount++;
      if (isCritical) {
        _mainUiCriticalUpdateCount++;
      }
    }
  }

  /// 启动主界面统计报告定时器（每10秒报告一次）
  void _startMainUiStatsReport() {
    _mainUiStatsReportTimer?.cancel();
    _mainUiStatsReportTimer = Timer.periodic(const Duration(seconds: 10), (
      timer,
    ) {
      if (_connectionService.isConnected) {
        if (_mainUiStatsStartTime != null) {
          final elapsed = DateTime.now().difference(_mainUiStatsStartTime!);
          if (elapsed.inSeconds > 0) {
            // 获取链路接收统计（当前仅 BLE 提供原生统计）
            final linkReceiveFreq = _connectionService.bleReceiveFrequency;
            final linkReceiveCount = _connectionService.bleReceiveCount;

            // 获取解析器统计
            final parserMainUiCounts = _mavlinkParser.mainUiMessageCounts;
            final parserMainUiTotal = _mavlinkParser.mainUiMessageTotal;
            final parserDataPackets = _mavlinkParser.totalDataPackets;

            // 若链路统计未初始化，尝试从解析器数据包数估算
            final effectiveLinkCount = linkReceiveCount > 0
                ? linkReceiveCount
                : parserDataPackets;
            final effectiveLinkFreq = linkReceiveFreq > 0
                ? linkReceiveFreq
                : (effectiveLinkCount / elapsed.inSeconds);

            // 计算频率
            final mainUiUpdateFreq = _mainUiUpdateCount / elapsed.inSeconds;
            final mainUiCriticalFreq =
                _mainUiCriticalUpdateCount / elapsed.inSeconds;
            final parseUpdateFreq = _mainUiParseUpdateCount / elapsed.inSeconds;
            final parserMainUiFreq = parserMainUiTotal / elapsed.inSeconds;
            final inboundPacketFreq = _inboundPacketCount / elapsed.inSeconds;

            debugPrint(
              '═══════════════════════════════════════════════════════════',
            );
            debugPrint('📊 [主界面刷新对比] 链路接收 vs 实际刷新');
            debugPrint(
              '═══════════════════════════════════════════════════════════',
            );
            debugPrint('【链路数据接收】');
            debugPrint(
              '   链路数据包接收频率: ${effectiveLinkFreq.toStringAsFixed(2)}Hz',
            );
            debugPrint('   链路总接收次数: $effectiveLinkCount');
            debugPrint('');
            debugPrint('【原始链路接收（全连接类型）】');
            debugPrint(
              '   原始数据包接收频率: ${inboundPacketFreq.toStringAsFixed(2)}Hz',
            );
            debugPrint('   原始数据包总数: $_inboundPacketCount');
            if (_lastInboundPacketAt != null) {
              final idleMs = DateTime.now()
                  .difference(_lastInboundPacketAt!)
                  .inMilliseconds;
              debugPrint('   距上次收包: ${idleMs}ms');
            }
            debugPrint('');
            debugPrint('【MAVLink消息解析】');
            debugPrint('   主界面相关消息总数: $parserMainUiTotal');
            debugPrint(
              '   主界面消息接收频率: ${parserMainUiFreq.toStringAsFixed(2)}Hz',
            );
            debugPrint('   数据包总数: $parserDataPackets');
            if (parserMainUiCounts.isNotEmpty) {
              debugPrint('   各消息详情:');
              final messageNames = {
                30: 'ATTITUDE',
                1: 'SYS_STATUS',
                24: 'GPS_RAW_INT',
                33: 'GLOBAL_POSITION_INT',
                74: 'VFR_HUD',
                147: 'BATTERY_STATUS',
                65: 'RC_CHANNELS',
              };
              parserMainUiCounts.forEach((msgId, count) {
                final name = messageNames[msgId] ?? 'MSG_$msgId';
                final freq = count / elapsed.inSeconds;
                debugPrint(
                  '     - $name (ID=$msgId): $count次, ${freq.toStringAsFixed(2)}Hz',
                );
              });
            }
            debugPrint('');
            debugPrint('【主界面实际刷新】');
            debugPrint('   总刷新次数: $_mainUiUpdateCount');
            debugPrint('   关键数据刷新: $_mainUiCriticalUpdateCount');
            debugPrint('   解析层回调次数: $_mainUiParseUpdateCount');
            debugPrint('   刷新频率: ${mainUiUpdateFreq.toStringAsFixed(2)}Hz');
            debugPrint(
              '   关键数据刷新频率: ${mainUiCriticalFreq.toStringAsFixed(2)}Hz',
            );
            debugPrint('   解析层回调频率: ${parseUpdateFreq.toStringAsFixed(2)}Hz');
            if (_uiLatencySamplesMs.isNotEmpty) {
              final sorted = List<int>.from(_uiLatencySamplesMs)..sort();
              final p50 = _percentileFromSorted(sorted, 0.50);
              final p95 = _percentileFromSorted(sorted, 0.95);
              final avg = sorted.reduce((a, b) => a + b) / sorted.length;
              debugPrint(
                '   端到端延迟(收包→UI): avg=${avg.toStringAsFixed(1)}ms, p50=${p50}ms, p95=${p95}ms, sample=${sorted.length}',
              );
            }
            debugPrint('');
            debugPrint('【对比分析】');

            // 计算差异（使用倍数而不是百分比，更直观）
            if (effectiveLinkFreq > 0 && parserMainUiFreq > 0) {
              final messageRatio = parserMainUiFreq / effectiveLinkFreq;
              debugPrint(
                '   链路接收 → 消息解析: ${messageRatio.toStringAsFixed(2)}倍 (${(messageRatio * 100).toStringAsFixed(1)}%)',
              );
              debugPrint(
                '     说明: 每个链路数据包平均包含 ${messageRatio.toStringAsFixed(2)} 个主界面相关消息',
              );
              if (messageRatio < 0.2) {
                debugPrint('   ⚠️ 消息解析率过低，可能存在分包或解析问题');
              } else if (messageRatio > 5.0) {
                debugPrint('   ⚠️ 消息解析率异常高，可能存在统计错误');
              }
            }

            if (parserMainUiFreq > 0 && mainUiUpdateFreq > 0) {
              final updateRatio = mainUiUpdateFreq / parserMainUiFreq;
              debugPrint(
                '   消息解析 → UI刷新回调: ${updateRatio.toStringAsFixed(2)}倍 (${(updateRatio * 100).toStringAsFixed(1)}%)',
              );
              debugPrint(
                '     说明: 每个主界面消息平均触发 ${updateRatio.toStringAsFixed(2)} 次onDataUpdated回调',
              );
              debugPrint(
                '     注意: 这是回调次数，实际UI刷新受节流机制限制，频率约为 ${mainUiCriticalFreq.toStringAsFixed(2)}Hz',
              );
              if (updateRatio < 0.5) {
                debugPrint('   ⚠️ UI刷新回调率过低，可能存在节流或过滤问题');
              } else if (updateRatio > 10.0) {
                debugPrint('   ⚠️ UI刷新回调率异常高，可能存在重复调用问题');
              }
            }

            if (effectiveLinkFreq > 0 && mainUiUpdateFreq > 0) {
              final overallRatio = mainUiUpdateFreq / effectiveLinkFreq;
              debugPrint(
                '   链路接收 → UI刷新回调: ${overallRatio.toStringAsFixed(2)}倍 (${(overallRatio * 100).toStringAsFixed(1)}%)',
              );
              debugPrint(
                '     说明: 每个链路数据包平均触发 ${overallRatio.toStringAsFixed(2)} 次onDataUpdated回调',
              );
              debugPrint(
                '     实际UI刷新频率: ${mainUiCriticalFreq.toStringAsFixed(2)}Hz (关键数据) / ${mainUiUpdateFreq.toStringAsFixed(2)}Hz (全部)',
              );
              if (overallRatio < 0.1) {
                debugPrint('   ❌ 整体转换率过低，数据在传输或解析过程中大量丢失！');
              } else if (overallRatio < 0.3) {
                debugPrint('   ⚠️ 整体转换率偏低，需要检查数据流和解析流程');
              }
            }

            // 额外分析：链路接收与数据包解析的一致性
            if (effectiveLinkCount > 0 && parserDataPackets > 0) {
              final packetRatio = parserDataPackets / effectiveLinkCount;
              if (packetRatio < 0.8 || packetRatio > 1.2) {
                debugPrint(
                  '   ⚠️ 链路接收与数据包解析不一致: 链路=${effectiveLinkCount}, 解析=${parserDataPackets}, 比例=${packetRatio.toStringAsFixed(2)}',
                );
                debugPrint('     可能原因: 数据包丢失、分包问题或统计时间不同步');
              } else {
                debugPrint(
                  '   ✅ 链路接收与数据包解析一致: 链路=${effectiveLinkCount}, 解析=${parserDataPackets}',
                );
              }
            }

            debugPrint(
              '═══════════════════════════════════════════════════════════',
            );
          }
        }
      } else {
        timer.cancel();
      }
    });
  }

  /// 停止主界面统计报告并重置统计
  void _stopMainUiStatsReport() {
    _mainUiStatsReportTimer?.cancel();
    _mainUiStatsReportTimer = null;
    _mainUiUpdateCount = 0;
    _mainUiCriticalUpdateCount = 0;
    _mainUiParseUpdateCount = 0;
    _inboundPacketCount = 0;
    _lastInboundPacketAt = null;
    _lastCriticalDataAt = null;
    _uiLatencySamplesMs.clear();
    _mainUiMessageCounts.clear();
    _mainUiStatsStartTime = null;
  }

  void _recordUiLatencySample() {
    // 优先用解析层回调时间（与本次 notify 配对），回退到包到达时间。
    final receivedAt = _lastCriticalDataAt ?? _lastInboundPacketAt;
    if (receivedAt == null) return;
    final latencyMs = DateTime.now().difference(receivedAt).inMilliseconds;
    if (latencyMs < 0 || latencyMs > 5000) return;
    _uiLatencySamplesMs.add(latencyMs);
    if (_uiLatencySamplesMs.length > _maxUiLatencySamples) {
      _uiLatencySamplesMs.removeAt(0);
    }
    // 起点一次性消费：避免同一次数据触发的多次 notify 重复采样。
    _lastCriticalDataAt = null;
  }

  int _percentileFromSorted(List<int> sorted, double q) {
    if (sorted.isEmpty) return 0;
    final clamped = q.clamp(0.0, 1.0);
    final idx = ((sorted.length - 1) * clamped).round();
    return sorted[idx];
  }

  /// 验证数据流响应（检查飞控是否正确响应数据流请求）
  void _verifyDataStreamResponse() {
    if (_usesConstrainedTelemetryStream) {
      final link = _isDtuCloudLink ? '4G数传' : 'BLE';
      debugPrint(
        '📡 [数据流验证] $link跳过50Hz验证（目标 ${_effectiveConstrainedStreamHz.toInt()}Hz）',
      );
      return;
    }
    if (_attitudeMessageStartTime == null || _attitudeMessageCount == 0) {
      debugPrint('⚠️ [数据流验证] 尚未收到ATTITUDE消息，无法验证数据流响应');
      return;
    }

    final elapsed = DateTime.now().difference(_attitudeMessageStartTime!);
    if (elapsed.inSeconds < 10) {
      // 数据接收时间太短，无法准确判断，延迟重试
      Future.delayed(const Duration(seconds: 5), () {
        if (_connectionService.isConnected) {
          _verifyDataStreamResponse();
        }
      });
      return;
    }

    final currentFreq = _attitudeMessageCount / elapsed.inSeconds;
    const expectedFreq = 50.0; // 期望的50Hz
    final linkFreq = _connectionService.bleReceiveFrequency;

    debugPrint('═══════════════════════════════════════════════════════════');
    debugPrint('📊 [数据流验证] 数据流响应验证结果');
    debugPrint('═══════════════════════════════════════════════════════════');
    debugPrint('   ATTITUDE消息接收频率: ${currentFreq.toStringAsFixed(2)}Hz');
    debugPrint('   期望频率: ${expectedFreq}Hz');
    debugPrint(
      '   链路数据接收频率: ${linkFreq > 0 ? linkFreq.toStringAsFixed(2) : "未统计"}Hz',
    );
    debugPrint('   总接收次数: $_attitudeMessageCount');
    debugPrint('   运行时间: ${elapsed.inSeconds}秒');

    final freqRatio = currentFreq / expectedFreq;

    if (freqRatio < 0.2) {
      // 频率低于期望的20%（<10Hz）
      debugPrint('❌ [数据流验证] 数据流响应异常！接收频率远低于期望值');
      debugPrint('   可能原因:');
      debugPrint('   1. 飞控未正确响应REQUEST_DATA_STREAM命令（50Hz）');
      debugPrint('   2. 参数加载与其他命令竞争了链路带宽');
      debugPrint('   3. 链路/飞控流控配置限制了发送频率');
      debugPrint('   4. 飞控可能不支持50Hz数据流');
      if (linkFreq > 0 && linkFreq > currentFreq * 2) {
        debugPrint(
          '   5. 链路接收正常但消息解析可能有问题（链路: ${linkFreq.toStringAsFixed(2)}Hz vs ATTITUDE: ${currentFreq.toStringAsFixed(2)}Hz）',
        );
      }

      // 添加告警
      final alertService = AlertService();
      alertService.addAlert(
        3, // ERROR级别
        '${AppText.ui('数据流响应异常：ATTITUDE消息频率仅')}${currentFreq.toStringAsFixed(1)}${AppText.ui('Hz（期望50Hz）')}',
        'DATASTREAM_RESPONSE',
      );
    } else if (freqRatio < 0.5) {
      // 频率低于期望的50%（10-25Hz）
      debugPrint('⚠️ [数据流验证] 数据流响应偏低，接收频率低于期望值');
      debugPrint('   建议检查:');
      debugPrint('   1. 飞控是否正确响应数据流请求（可能需要重新请求）');
      debugPrint('   2. 参数加载阶段是否仍有额外命令抢占链路');
      debugPrint('   3. 飞控链路配置是否限制了发送频率');
    } else if (freqRatio >= 0.8) {
      // 频率达到期望的80%以上（≥40Hz）
      debugPrint('✅ [数据流验证] 数据流响应正常，接收频率接近期望值');
    } else {
      // 频率在50%-80%之间（25-40Hz）
      debugPrint('ℹ️ [数据流验证] 数据流响应中等，接收频率略低于期望值');
      debugPrint('   建议: 检查BLE连接参数或飞控配置');
    }
    debugPrint('═══════════════════════════════════════════════════════════');
  }
}
